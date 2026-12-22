import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/session.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'host_illustration.dart';
import 'keys_screen.dart';
import 'linux_env_screen.dart';
import 'profile_edit_screen.dart';
import 'settings_screen.dart';
import 'terminal_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _HostFilter _filter = _HostFilter.all;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final Set<String> _collapsed = {};
  bool _opening = false;
  bool _quickBusy = false;

  bool _matches(SshProfile p, String q, Store store) {
    if (q.isEmpty) return true;
    final jump = store.profileById(p.jumpHostId);
    return p.displayName.toLowerCase().contains(q) ||
        p.name.toLowerCase().contains(q) ||
        p.host.toLowerCase().contains(q) ||
        p.user.toLowerCase().contains(q) ||
        p.group.toLowerCase().contains(q) ||
        p.address.toLowerCase().contains(q) ||
        '${p.host}:${p.port}'.toLowerCase().contains(q) ||
        (jump != null && jump.displayName.toLowerCase().contains(q));
  }

  List<SshProfile> _filtered(Store store, String q) =>
      store.profiles.where((p) => _matches(p, q, store)).toList()..sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );

  /// Text that clearly names a connection target rather than a search term.
  bool _isExplicitAddress(String text) =>
      text.contains('@') ||
      text.contains('://') ||
      text.startsWith('[') ||
      RegExp(r':\d+$').hasMatch(text);

  /// Pushes a route once; double taps while a screen is opening are ignored.
  Future<void> _push(Widget screen) async {
    if (_opening) return;
    _opening = true;
    try {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => screen));
    } finally {
      _opening = false;
    }
  }

  void _connect(SshProfile p) {
    if (_opening) return;
    context.read<SessionManager>().open(p);
    _push(const TerminalScreen());
  }

  void _openSftp(SshProfile p) {
    if (_opening) return;
    context.read<SessionManager>().openSftp(p);
    _push(const TerminalScreen());
  }

  Future<void> _edit([SshProfile? p]) async {
    final store = context.read<Store>();
    final count = store.profiles.length;
    await _push(ProfileEditScreen(profile: p));
    if (mounted && p == null && store.profiles.length > count) {
      setState(() {
        _filter = _HostFilter.all;
        _collapsed.remove(store.profiles.last.group);
      });
    }
  }

  void _updateSearch(String _) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  Future<void> _quickConnect() async {
    final l10n = AppLocalizations.of(context);
    final text = _search.text.trim();
    if (text.isEmpty) return;
    final store = context.read<Store>();
    final q = text.toLowerCase();
    final matches = _filtered(store, q);
    final explicit = _isExplicitAddress(text);
    if (matches.isNotEmpty) {
      final exact = matches
          .where(
            (p) =>
                p.displayName.toLowerCase() == q ||
                p.name.toLowerCase() == q ||
                p.host.toLowerCase() == q ||
                p.address.toLowerCase() == q ||
                '${p.host}:${p.port}' == q,
          )
          .firstOrNull;
      if (exact != null) {
        _connect(exact);
        return;
      }
      if (!explicit) {
        _connect(matches.first);
        return;
      }
    }
    final parsed = SshProfile.parseQuick(text);
    if (parsed == null) {
      toast(l10n.invalidAddress);
      return;
    }
    if (_quickBusy) return;
    _quickBusy = true;
    try {
      // Reuse the saved endpoint, or persist it so a remembered password has a
      // profile that can later be deleted.
      final same = store.profiles
          .where(
            (e) =>
                e.host == parsed.host &&
                e.port == parsed.port &&
                e.user == parsed.user,
          )
          .firstOrNull;
      final target = same ?? parsed;
      if (same == null) await store.saveProfile(parsed);
      if (!mounted) return;
      _connect(target);
    } catch (e) {
      toast(l10n.quickConnectFailed('$e'));
    } finally {
      _quickBusy = false;
    }
  }

  void _openLocalShell() {
    if (_opening) return;
    context.read<SessionManager>().openLocalShell();
    _push(const TerminalScreen());
  }

  Future<void> _openLinuxEnv() async {
    if (_opening) return;
    _opening = true;
    try {
      final mgr = context.read<SessionManager>();
      await mgr.linuxEnv.refresh();
      if (!mounted) return;
      if (mgr.linuxEnv.isReady) {
        mgr.openLinuxEnv();
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const TerminalScreen()));
      } else {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const LinuxEnvScreen()));
      }
    } finally {
      _opening = false;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = context.watch<Store>();
    final sessions = context.watch<SessionManager>();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final q = _search.text.trim().toLowerCase();
    final searching = q.isNotEmpty;
    final filtered = _filtered(store, q);
    final hasHosts = store.profiles.isNotEmpty;
    final filter = searching ? _HostFilter.all : _filter;
    switch (filter) {
      case _HostFilter.favorites:
        filtered.removeWhere((p) => !p.isFavorite);
      case _HostFilter.recent:
        filtered.removeWhere((p) => p.lastUsed == null);
        filtered.sort((a, b) => b.lastUsed!.compareTo(a.lastUsed!));
      case _HostFilter.all:
        break;
    }
    final groups = <String, List<SshProfile>>{};
    final grouped =
        !searching &&
        filter == _HostFilter.all &&
        filtered.any((p) => p.group.isNotEmpty);
    for (final p in filtered) {
      groups.putIfAbsent(grouped ? p.group : '', () => []).add(p);
    }
    final names = groups.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (names.remove('')) names.add('');

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 20,
        title: Row(
          children: [
            Icon(Icons.terminal_rounded, color: colors.primary, size: 32),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.appName,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.6,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.sshKeys,
            icon: const Icon(Icons.key_rounded),
            onPressed: () => _push(const KeysScreen()),
          ),
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _push(const SettingsScreen()),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                _searchHeader(context),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
                  sliver: SliverList.list(
                    children: [
                      if (searching) ...[
                        if (_isExplicitAddress(q) ||
                            RegExp(r'^[\w.-]+$').hasMatch(q))
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: FilledButton.icon(
                              icon: const Icon(Icons.bolt),
                              label: Text(l10n.quickConnect),
                              onPressed: _quickConnect,
                            ),
                          ),
                        if (filtered.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              l10n.noHostsMatch(_search.text.trim()),
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ] else ...[
                        const SizedBox(height: 8),
                        _Launchers(
                          onLocal: _openLocalShell,
                          onLinux: _openLinuxEnv,
                        ),
                        if (sessions.sessions.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: Icon(
                                Icons.tab_rounded,
                                color: colors.primary,
                              ),
                              title: Text(
                                l10n.openTabs(sessions.sessions.length),
                              ),
                              subtitle: Text(
                                l10n.connectedCount(sessions.connectedCount),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _push(const TerminalScreen()),
                            ),
                          ),
                        ],
                        if (!hasHosts)
                          _empty(context)
                        else ...[
                          _hostHeader(context),
                          if (filtered.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Text(
                                filter == _HostFilter.favorites
                                    ? l10n.noFavorites
                                    : l10n.noRecent,
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                      ],
                      const SizedBox(height: 8),
                      for (final name in names) ...[
                        if (grouped) _groupHeader(name, groups[name]!.length),
                        if (!grouped || !_collapsed.contains(name))
                          for (final p in groups[name]!)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _ProfileTile(
                                profile: p,
                                onConnect: () => _connect(p),
                                onSftp: () => _openSftp(p),
                                onEdit: () => _edit(p),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return PinnedHeaderSliver(
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
          child: TextField(
            controller: _search,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onChanged: _updateSearch,
            onSubmitted: (_) => _quickConnect(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: l10n.homeSearchHint,
              hintStyle: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.clear,
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _updateSearch('');
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hostHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.hosts,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(l10n.newHost),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final value in _HostFilter.values)
              ChoiceChip(
                showCheckmark: false,
                avatar: switch (value) {
                  _HostFilter.all => null,
                  _HostFilter.favorites => const Icon(
                    Icons.star_outline_rounded,
                    size: 18,
                  ),
                  _HostFilter.recent => const Icon(Icons.history, size: 18),
                },
                label: Text(switch (value) {
                  _HostFilter.all => l10n.all,
                  _HostFilter.favorites => l10n.favorites,
                  _HostFilter.recent => l10n.recent,
                }),
                selected: value == _filter,
                onSelected: (_) => setState(() => _filter = value),
              ),
          ],
        ),
      ],
    );
  }

  Widget _groupHeader(String name, int count) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      expanded: !_collapsed.contains(name),
      child: InkWell(
        onTap: () => setState(() {
          if (!_collapsed.add(name)) {
            _collapsed.remove(name);
          }
        }),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                _collapsed.contains(name)
                    ? Icons.chevron_right
                    : Icons.expand_more,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name.isEmpty ? l10n.ungrouped : name,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text('$count', style: theme.textTheme.labelMedium),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        top: (MediaQuery.sizeOf(context).height * .07).clamp(20, 72),
      ),
      child: Column(
        children: [
          const HostIllustration(),
          const SizedBox(height: 12),
          Text(
            l10n.noHosts,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 310),
            child: Text(
              l10n.noHostsHelp,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: Text(l10n.newHost),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => SettingsScreen.importTabby(context),
            icon: const Icon(Icons.file_upload_outlined, size: 19),
            label: Text(l10n.importFromTabby),
          ),
        ],
      ),
    );
  }
}

enum _HostFilter { all, favorites, recent }

class _Launchers extends StatelessWidget {
  const _Launchers({required this.onLocal, required this.onLinux});
  final VoidCallback onLocal;
  final VoidCallback onLinux;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    Widget tile(
      IconData icon,
      Color color,
      String title,
      String detail,
      VoidCallback onTap,
    ) {
      return Card(
        clipBehavior: Clip.antiAlias,
        color: Color.alphaBlend(color.withValues(alpha: .08), colors.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: color.withValues(alpha: .25)),
        ),
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(icon, size: 26, color: color),
                      Icon(Icons.arrow_outward_rounded, size: 18, color: color),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final local = tile(
      Icons.terminal_rounded,
      colors.primary,
      l10n.localTerminal,
      l10n.androidShell,
      onLocal,
    );
    final linux = tile(
      Icons.layers_outlined,
      theme.brightness == Brightness.dark
          ? const Color(0xFFC0A8FF)
          : const Color(0xFF7046B8),
      l10n.linuxEnv,
      l10n.ubuntuLabel,
      onLinux,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth < MediaQuery.textScalerOf(context).scale(16) * 16) {
          return Column(children: [local, const SizedBox(height: 12), linux]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: local),
              const SizedBox(width: 12),
              Expanded(child: linux),
            ],
          ),
        );
      },
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.onConnect,
    required this.onSftp,
    required this.onEdit,
  });

  final SshProfile profile;
  final VoidCallback onConnect;
  final VoidCallback onSftp;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    final l10n = AppLocalizations.of(context);
    final color = Color(
      profile.color ?? Theme.of(context).colorScheme.primary.toARGB32(),
    );
    final jump = store.profileById(profile.jumpHostId);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onConnect,
        onLongPress: onEdit,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 4, 11),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withValues(alpha: 0.18),
                child: Text(
                  profile.displayName.isEmpty
                      ? '?'
                      : profile.displayName.characters.first.toUpperCase(),
                  style: TextStyle(
                    color: Color.lerp(
                      color,
                      Theme.of(context).colorScheme.onSurface,
                      .45,
                    ),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            profile.displayName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (profile.isFavorite)
                          const Padding(
                            padding: EdgeInsetsDirectional.only(start: 4),
                            child: Icon(
                              Icons.star,
                              size: 14,
                              color: Colors.amber,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        profile.address,
                        if (jump != null) l10n.viaHost(jump.displayName),
                        if (profile.forwards.isNotEmpty)
                          l10n.forwardCount(profile.forwards.length),
                      ].join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.openSftp,
                icon: const Icon(Icons.folder_open_outlined),
                onPressed: onSftp,
              ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  switch (v) {
                    case 'connect':
                      onConnect();
                    case 'sftp':
                      onSftp();
                    case 'edit':
                      onEdit();
                    case 'fav':
                      profile.isFavorite = !profile.isFavorite;
                      await store.saveProfile(profile);
                    case 'dup':
                      final c = profile.copy();
                      final dup = SshProfile.fromJson({
                        ...c.toJson(),
                        'id': null,
                        'name': l10n.hostCopyName(profile.displayName),
                        'lastUsed': null,
                      });
                      await store.saveProfile(dup);
                    case 'delete':
                      if (await confirm(
                        l10n.deleteHostTitle,
                        l10n.deleteHostConfirm(profile.displayName),
                        ok: l10n.delete,
                        destructive: true,
                      )) {
                        await store.deleteProfile(profile);
                      }
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'connect', child: Text(l10n.connect)),
                  PopupMenuItem(value: 'sftp', child: Text(l10n.openSftp)),
                  PopupMenuItem(value: 'edit', child: Text(l10n.edit)),
                  PopupMenuItem(
                    value: 'fav',
                    child: Text(
                      profile.isFavorite
                          ? l10n.removeFavorite
                          : l10n.addFavorite,
                    ),
                  ),
                  PopupMenuItem(value: 'dup', child: Text(l10n.duplicate)),
                  PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
