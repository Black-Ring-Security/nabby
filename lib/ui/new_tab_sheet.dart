import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/host_search.dart';
import '../models/profile.dart';
import '../services/platform_info.dart';
import '../services/session.dart';
import 'desktop/desktop_tokens.dart';
import '../services/store.dart';

enum TabAction { terminal, files, edit, duplicate, local, linux }

typedef TabChoice = ({TabAction action, SshProfile? profile});

Future<TabChoice?> chooseNewTab(BuildContext context) =>
    showModalBottomSheet<TabChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _NewTabSheet(),
    );

class _NewTabSheet extends StatefulWidget {
  const _NewTabSheet();

  @override
  State<_NewTabSheet> createState() => _NewTabSheetState();
}

class _NewTabSheetState extends State<_NewTabSheet> {
  final _search = TextEditingController();
  final _inputKey = GlobalKey();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _choose(TabAction action, [SshProfile? profile]) {
    Navigator.pop<TabChoice>(context, (action: action, profile: profile));
  }

  void _filter(String _) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  int _order(SshProfile a, SshProfile b) {
    if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
    final time = (b.lastUsed?.millisecondsSinceEpoch ?? 0).compareTo(
      a.lastUsed?.millisecondsSinceEpoch ?? 0,
    );
    if (time != 0) return time;
    return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final store = context.watch<Store>();
    final active = context.watch<SessionManager>().activeTerminal;
    final result = HostSearch(store.profiles, _search.text);
    final hosts = result.matches..sort(_order);
    final searching = _search.text.trim().isNotEmpty;
    final quick = result.quick;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final shortcuts = <Widget>[
      if (!searching) ...[
        if (active != null && !active.isLocal)
          ListTile(
            leading: const Icon(Icons.copy_all_rounded),
            title: Text(
              l10n.duplicateTabNamed(active.profile.displayName),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _choose(TabAction.duplicate),
          ),
        ListTile(
          leading: const Icon(Icons.terminal_rounded),
          title: Text(l10n.localTerminal),
          subtitle: Text(l10n.androidShell),
          onTap: () => _choose(TabAction.local),
        ),
        if (!isDesktopPlatform)
          ListTile(
            leading: const Icon(Icons.layers_outlined),
            title: Text(l10n.linuxEnv),
            subtitle: const Text('Ubuntu'),
            onTap: () => _choose(TabAction.linux),
          ),
        if (hosts.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
            child: Text(l10n.hosts, style: theme.textTheme.titleSmall),
          ),
      ],
      if (quick != null)
        ListTile(
          leading: Icon(Icons.add, color: cs.primary),
          title: Text(l10n.newHost),
          subtitle: _address(quick),
          onTap: () => _choose(TabAction.edit, quick),
        ),
      if (hosts.isEmpty && quick == null)
        if (searching)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(l10n.noMatches, textAlign: TextAlign.center),
          )
        else
          ListTile(
            leading: Icon(Icons.add, color: cs.primary),
            title: Text(l10n.newHost),
            onTap: () => _choose(TabAction.edit),
          ),
    ];

    Widget search() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: TextField(
        key: _inputKey,
        controller: _search,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.search,
        onChanged: _filter,
        onSubmitted: (_) {
          final target = HostSearch(store.profiles, _search.text);
          if (target.saved != null) {
            _choose(TabAction.terminal, target.saved);
          } else if (target.quick != null) {
            _choose(TabAction.edit, target.quick);
          }
        },
        decoration: InputDecoration(
          hintText: l10n.homeSearchHint,
          hintStyle: theme.textTheme.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant,
          ),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.clear,
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    _filter('');
                  },
                ),
        ),
      ),
    );

    final sheetPadding = Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (_, bounds) {
            final compact = bounds.maxHeight < 340 || keyboard > 0;
            final tiny = bounds.maxHeight < 164;
            return SizedBox(
              height: compact
                  ? bounds.maxHeight
                  : math.min(bounds.maxHeight * .82, 700),
              child: Column(
                children: [
                  if (!compact)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        18,
                        10,
                        6,
                        2,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.openNewTab,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          if (hosts.isNotEmpty || searching)
                            IconButton(
                              tooltip: l10n.newHost,
                              icon: const Icon(Icons.add),
                              onPressed: () => _choose(TabAction.edit, quick),
                            ),
                          IconButton(
                            tooltip: l10n.close,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                  if (!tiny) search(),
                  Expanded(
                    child: ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(bottom: 12),
                      itemCount:
                          hosts.length + shortcuts.length + (tiny ? 1 : 0),
                      itemBuilder: (_, index) {
                        if (tiny && index == 0) return search();
                        final i = index - (tiny ? 1 : 0);
                        if (i < shortcuts.length) return shortcuts[i];
                        final host = hosts[i - shortcuts.length];
                        return ListTile(
                          key: ValueKey(host.id),
                          leading: Icon(
                            host.isFavorite
                                ? Icons.star_rounded
                                : Icons.dns_outlined,
                            color: host.isFavorite
                                ? const Color(0xffda9e29)
                                : (host.color == null
                                      ? cs.primary
                                      : Color(host.color!)),
                          ),
                          title: Text(
                            host.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: host.name.isEmpty ? null : _address(host),
                          trailing: IconButton(
                            tooltip: l10n.openSftp,
                            icon: const Icon(Icons.folder_outlined),
                            onPressed: () => _choose(TabAction.files, host),
                          ),
                          onTap: () => _choose(TabAction.terminal, host),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (!isDesktopPlatform) return sheetPadding;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: DesktopTokens.sheetMaxWidth,
        ),
        child: sheetPadding,
      ),
    );
  }

  Widget _address(SshProfile host) => Text(
    host.address,
    textDirection: TextDirection.ltr,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 12),
  );
}
