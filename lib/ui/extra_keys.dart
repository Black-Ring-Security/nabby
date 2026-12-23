import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../l10n/app_localizations.dart';
import '../services/interactive_terminal.dart';

/// Termux-style row of keys missing from phone keyboards.
class ExtraKeysBar extends StatelessWidget {
  const ExtraKeysBar({
    super.key,
    required this.session,
    required this.onPaste,
    this.onSelect,
    this.onFind,
    this.compact = false,
  });

  final InteractiveTerminalSession session;
  final VoidCallback onPaste;
  final VoidCallback? onSelect;
  final VoidCallback? onFind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    Widget key(
      String label, {
      VoidCallback? onTap,
      bool active = false,
      IconData? icon,
      bool repeat = false,
    }) {
      return _Key(
        label: label,
        icon: icon,
        active: active,
        repeat: repeat,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap?.call();
        },
        // Repeats fire the action without a haptic tick on every step.
        onRepeat: repeat ? onTap : null,
      );
    }

    void k(TerminalKey t) => session.sendKey(t);
    void text(String s) => session.terminal.textInput(s);

    final row1 = [
      key('ESC', onTap: () => k(TerminalKey.escape)),
      key('TAB', onTap: () => k(TerminalKey.tab)),
      key('CTRL', active: session.ctrlLatched, onTap: session.toggleCtrl),
      key('ALT', active: session.altLatched, onTap: session.toggleAlt),
      key('SHIFT', active: session.shiftLatched, onTap: session.toggleShift),
      key('↑', repeat: true, onTap: () => k(TerminalKey.arrowUp)),
      key('↓', repeat: true, onTap: () => k(TerminalKey.arrowDown)),
      key('←', repeat: true, onTap: () => k(TerminalKey.arrowLeft)),
      key('→', repeat: true, onTap: () => k(TerminalKey.arrowRight)),
    ];
    final row2 = [
      key(l10n.paste, icon: Icons.content_paste_rounded, onTap: onPaste),
      if (onFind != null)
        key(l10n.findInTerminal, icon: Icons.search_rounded, onTap: onFind),
      if (onSelect != null)
        key(l10n.selectText, icon: Icons.text_fields, onTap: onSelect),
      key('/', onTap: () => text('/')),
      key('-', onTap: () => text('-')),
      key('|', onTap: () => text('|')),
      key('~', onTap: () => text('~')),
      key('ENTER', onTap: () => k(TerminalKey.enter)),
      key('BKSP', onTap: () => k(TerminalKey.backspace)),
      key('HOME', onTap: () => k(TerminalKey.home)),
      key('END', onTap: () => k(TerminalKey.end)),
      key('PGUP', onTap: () => k(TerminalKey.pageUp)),
      key('PGDN', onTap: () => k(TerminalKey.pageDown)),
      key('^C', onTap: () => text('\x03')),
      key('^D', onTap: () => text('\x04')),
      key('^Z', onTap: () => text('\x1a')),
      key('^L', onTap: () => text('\x0c')),
      key('^R', onTap: () => text('\x12')),
      key('DEL', onTap: () => k(TerminalKey.delete)),
      for (var i = 1; i <= 12; i++)
        key('F$i', onTap: () => k(TerminalKey.values.byName('f$i'))),
    ];
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Directionality(
          // The shell's left/right keys must not swap positions in Arabic.
          textDirection: TextDirection.ltr,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!compact)
                SizedBox(
                  height: 44,
                  child: Row(
                    children: [for (final w in row1) Expanded(child: w)],
                  ),
                ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    if (compact)
                      for (final w in row1) SizedBox(width: 48, child: w),
                    for (final w in row2) SizedBox(width: 48, child: w),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Key extends StatefulWidget {
  const _Key({
    required this.label,
    required this.onTap,
    this.onRepeat,
    this.icon,
    this.active = false,
    this.repeat = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final VoidCallback? onRepeat;
  final bool active;
  final bool repeat;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _down = false;
  bool _repeating = false;
  Timer? _repeatTimer;

  void _startRepeat() {
    if (!widget.repeat || _repeating) return;
    _repeating = true;
    HapticFeedback.selectionClick();
    _repeatTimer = Timer(const Duration(milliseconds: 50), _tick);
  }

  void _tick() {
    if (!_repeating || !mounted) {
      _stopRepeat();
      return;
    }
    widget.onRepeat?.call();
    if (!_repeating || !mounted) return;
    _repeatTimer = Timer(const Duration(milliseconds: 60), _tick);
  }

  void _stopRepeat() {
    _repeating = false;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void deactivate() {
    _stopRepeat();
    super.deactivate();
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = widget.active ? cs.onPrimary : cs.onSurface;
    return Semantics(
      button: true,
      toggled:
          widget.label == 'CTRL' ||
              widget.label == 'ALT' ||
              widget.label == 'SHIFT'
          ? widget.active
          : null,
      label: widget.label.isEmpty ? null : widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () {
          _stopRepeat();
          setState(() => _down = false);
        },
        onTap: widget.onTap,
        onLongPressStart: widget.repeat ? (_) => _startRepeat() : null,
        onLongPressCancel: () {
          _stopRepeat();
          setState(() => _down = false);
        },
        onLongPressEnd: (_) {
          _stopRepeat();
          setState(() => _down = false);
        },
        child: ExcludeSemantics(
          child: Container(
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.active
                  ? cs.primary
                  : _down
                  ? cs.onSurface.withValues(alpha: 0.18)
                  : cs.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(6),
            ),
            child: widget.icon != null
                ? Icon(widget.icon, size: 20, color: cs.primary)
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: fg,
                        fontFamily: 'SourceCodePro',
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
