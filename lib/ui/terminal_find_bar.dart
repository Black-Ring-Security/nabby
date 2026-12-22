import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../l10n/app_localizations.dart';
import '../services/session.dart';
import '../services/terminal_search.dart';

class TerminalFindBar extends StatefulWidget {
  const TerminalFindBar({
    required this.session,
    required this.scroll,
    required this.onClose,
    super.key,
  });

  final InteractiveTerminalSession session;
  final ScrollController scroll;
  final VoidCallback onClose;

  @override
  State<TerminalFindBar> createState() => _TerminalFindBarState();
}

class _TerminalFindBarState extends State<TerminalFindBar> {
  static const _limit = 1000;
  final _input = TextEditingController();
  Timer? _debounce;
  List<BufferRangeLine> _matches = [];
  int _index = 0;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    widget.session.terminal.addListener(_onOutput);
  }

  void _onOutput() {
    // Do not re-scan the entire history on each incoming SSH packet. The
    // selected highlight is anchored to its cells while new lines arrive.
    _changed = true;
  }

  void _search() {
    _debounce?.cancel();
    final buffer = widget.session.terminal.buffer;
    final matches = findInTerminal(buffer, _input.text, limit: _limit + 1);
    _changed = false;
    setState(() {
      _matches = matches;
      _index = 0;
    });
    _reveal();
  }

  void _step(int direction) {
    if (_debounce?.isActive == true) {
      _search();
      return;
    }
    if (_changed) {
      final anchor = widget.session.findRange?.begin;
      _matches = findInTerminal(
        widget.session.terminal.buffer,
        _input.text,
        limit: _limit + 1,
      );
      final current = _matches.indexWhere((match) => match.begin == anchor);
      _index = current < 0 ? 0 : current;
      _changed = false;
    }
    final total = _matches.length.clamp(0, _limit);
    setState(() => _index = total == 0 ? 0 : (_index + direction) % total);
    _reveal();
  }

  void _reveal() {
    final match = _matches.isEmpty ? null : _matches[_index];
    widget.session.highlightFind(match);
    if (match == null || !widget.scroll.hasClients) return;
    final position = widget.scroll.position;
    final lineHeight =
        (position.maxScrollExtent + position.viewportDimension) /
        widget.session.terminal.buffer.lines.length;
    final target =
        (match.begin.y + .5) * lineHeight - position.viewportDimension / 2;
    widget.scroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    final session = widget.session;
    session.terminal.removeListener(_onOutput);
    // The controller also drives the selection toolbar. Do not notify that
    // widget during element teardown.
    scheduleMicrotask(() => session.highlightFind(null));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final count = _matches.length;
    final label = count == 0
        ? (_input.text.isEmpty ? '' : l10n.noMatches)
        : '${_index + 1}/${count > _limit ? '$_limit+' : count}';
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): () =>
            _step(1),
      },
      child: Material(
        color: theme.colorScheme.surface,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 0, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 170),
                      _search,
                    );
                  },
                  onSubmitted: (_) => _step(-1),
                  onEditingComplete: () {},
                  decoration: InputDecoration(
                    hintText: l10n.terminalSearchHint,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              if (label.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Semantics(
                    liveRegion: true,
                    label: label,
                    child: ExcludeSemantics(
                      child: Text(
                        count == 0 ? '0/0' : label,
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: l10n.previousMatch,
                onPressed: count == 0 ? null : () => _step(1),
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
              ),
              IconButton(
                tooltip: l10n.nextMatch,
                onPressed: count == 0 ? null : () => _step(-1),
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
              IconButton(
                tooltip: l10n.closeSearch,
                onPressed: widget.onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
