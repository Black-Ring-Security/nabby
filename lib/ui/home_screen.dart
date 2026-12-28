import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/host_search.dart';
import '../models/profile.dart';
import '../services/platform_info.dart';
import '../services/session.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'host_illustration.dart';
import 'host_tile.dart';
import 'keys_screen.dart';
import 'linux_env_screen.dart';
import 'profile_edit_screen.dart';
import 'session_switcher.dart';
import 'backup_actions.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _HostFilter { all, favorites, recent }

class _HomeScreenState extends State<HomeScreen> {
  _HostFilter _filter = _HostFilter.all;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _collapsed = <String>{};
  bool _opening = false;
  bool _quickBusy = false;
  String? _cachedSearchQuery;
  int _cachedProfilesRevision = -1;
  HostSearch? _cachedSearchResult;

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<T?> _push<T>(Widget screen) async {
    if (_opening) return null;
    _opening = true;
    FocusScope.of(context).unfocus();
    try {
      return await Navigator.of(
        context,
      ).push<T>(MaterialPageRoute(builder: (_) => screen));
    } finally {
      _opening = false;
    }
  }

  void _connect(SshProfile profile, {bool newTab = false}) {
    if (_opening || context.read<SessionManager>().workspaceVisible) return;
    FocusScope.of(context).unfocus();
    final sessions = context.read<SessionManager>();
    if (newTab) {
      sessions.open(profile);
    } else {
      sessions.resumeOrOpen(profile);
    }
  }

  Future<void> _edit({SshProfile? profile, SshProfile? initial}) async {
    final result = await _push<SavedHost>(
      ProfileEditScreen(profile: profile, initial: initial),
    );
    if (!mounted || result == null) return;
    setState(() {
      _collapsed.remove(result.profile.group);
      if (profile == null) {
        _filter = _HostFilter.all;
        _search.clear();
      }
    });
    if (result.connect) _connect(result.profile, newTab: true);
  }

  void _updateSearch(String _) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  void _clearSearch() {
    _search.clear();
    FocusScope.of(context).unfocus();
    _updateSearch('');
  }

  HostSearch _searchHosts(Store store) {
    final query = _search.text;
    if (_cachedSearchResult == null ||
        _cachedSearchQuery != query ||
        _cachedProfilesRevision != store.profilesRevision) {
      _cachedSearchQuery = query;
      _cachedProfilesRevision = store.profilesRevision;
      _cachedSearchResult = HostSearch(store.profiles, query);
    }
    return _cachedSearchResult!;
  }

  Future<void> _quickConnect() async {
    if (_quickBusy || _opening || _search.text.trim().isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    final result = _searchHosts(store);
    if (result.saved != null) {
      _connect(result.saved!);
      return;
    }
    final quick = result.quick;
    if (quick == null) {
      toast(result.matches.isEmpty ? l10n.invalidAddress : l10n.chooseHost);
      return;
    }
    setState(() => _quickBusy = true);
    try {
      await store.saveProfile(quick);
      if (!mounted) return;
      _clearSearch();
      _connect(quick);
    } catch (_) {
      toast(l10n.hostSaveFailed);
    } finally {
      if (mounted) setState(() => _quickBusy = false);
    }
  }

  Future<void> _openLinuxEnv() async {
    if (_opening) return;
    _opening = true;
    try {
      final mgr = context.read<SessionManager>();
      await mgr.linuxEnv.refresh();
      if (!mounted || mgr.workspaceVisible) return;
      if (mgr.linuxEnv.isReady) {
        mgr.openLinuxEnv();
      } else {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const LinuxEnvScreen()));
      }
    } catch (e) {
      if (mounted) toast(AppLocalizations.of(context).failedWithError('$e'));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = context.watch<Store>();
    final sessions = context.read<SessionManager>();
    final workspaceVisible = context.select<SessionManager, bool>(
      (manager) => manager.workspaceVisible,
    );
    final hasSessions = context.select<SessionManager, bool>(
      (manager) => manager.sessions.isNotEmpty,
    );
    final searching = _search.text.trim().isNotEmpty;
    final hasHosts = store.profiles.isNotEmpty;
    final result = _searchHosts(store);
    final filtered = List<SshProfile>.of(result.matches);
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
    final grouped =
        !searching &&
        filter == _HostFilter.all &&
        filtered.any((p) => p.group.isNotEmpty);
    final groups = <String, List<SshProfile>>{};
    for (final p in filtered) {
      groups.putIfAbsent(grouped ? p.group : '', () => []).add(p);
    }
    final names = groups.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    if (names.remove('')) names.add('');

    final device = _Launchers(
      compact: hasHosts,
      onLocal: () => sessions.openLocalShell(),
      onLinux: _openLinuxEnv,
    );
    final wide =
        MediaQuery.sizeOf(context).width >= 840 && hasHosts && !searching;

    return PopScope(
      canPop: !searching || workspaceVisible,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !workspaceVisible) _clearSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 66,
          titleSpacing: 0,
          title: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1040 : 720),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
                child: Row(
                  children: [
                    const NabbyMark(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.appName,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.8,
                        ),
                      ),
                    ),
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
                  ],
                ),
              ),
            ),
          ),
        ),
        // Desktop shows open sessions in the sidebar instead of this dock.
        bottomNavigationBar: hasSessions && !searching && !isDesktopPlatform
            ? const SessionDock()
            : null,
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1040 : 720),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: CustomScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      slivers: [
                        _searchHeader(context),
                        if (!searching && !hasHosts)
                          SliverLayoutBuilder(
                            builder: (context, constraints) =>
                                SliverToBoxAdapter(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight:
                                          constraints.remainingPaintExtent,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        18,
                                        10,
                                        18,
                                        24,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceEvenly,
                                        children: [
                                          _empty(context),
                                          const SizedBox(height: 20),
                                          device,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          )
                        else ...[
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                            sliver: SliverList.list(
                              children: [
                                if (searching)
                                  _searchResults(result)
                                else ...[
                                  if (!wide) ...[
                                    device,
                                    const SizedBox(height: 20),
                                  ],
                                  _hostHeader(context),
                                  if (filtered.isEmpty)
                                    _message(
                                      filter == _HostFilter.favorites
                                          ? l10n.noFavorites
                                          : l10n.noRecent,
                                    ),
                                ],
                              ],
                            ),
                          ),
                          for (final name in names) ...[
                            if (grouped)
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: _groupHeader(
                                    name,
                                    groups[name]!.length,
                                  ),
                                ),
                              ),
                            if (!grouped || !_collapsed.contains(name))
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                sliver: SliverList.builder(
                                  itemCount: groups[name]!.length,
                                  itemBuilder: (context, i) {
                                    final p = groups[name]![i];
                                    return Padding(
                                      key: ValueKey(p.id),
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: HostTile(
                                        profile: p,
                                        recent: filter == _HostFilter.recent,
                                        onConnect: () => _connect(p),
                                        onNew: () => _connect(p, newTab: true),
                                        onEdit: () => _edit(profile: p),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                          const SliverToBoxAdapter(child: SizedBox(height: 32)),
                        ],
                      ],
                    ),
                  ),
                  if (wide)
                    SizedBox(
                      width: 276,
                      child: SingleChildScrollView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          8,
                          20,
                          24,
                        ),
                        child: device,
                      ),
                    ),
                ],
              ),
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
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
          child: TextField(
            controller: _search,
            readOnly: _quickBusy,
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
                      onPressed: _quickBusy ? null : _clearSearch,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _message(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 8),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  Widget _searchResults(HostSearch result) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final target = result.quick;
    if (target == null) {
      if (result.matches.isEmpty) return _message(l10n.invalidAddress);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          result.saved == null ? l10n.chooseHost : l10n.hosts,
          style: theme.textTheme.titleSmall,
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              target.address,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'SourceCodePro',
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.addressSaved,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  icon: _quickBusy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt),
                  label: Text(l10n.quickConnect),
                  onPressed: _quickBusy ? null : _quickConnect,
                ),
                OutlinedButton(
                  onPressed: _quickBusy ? null : () => _edit(initial: target),
                  child: Text(l10n.edit),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _hostHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.hosts,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: -.4,
                ),
              ),
            ),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: () => _edit(),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(48, 42),
                  ),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(l10n.newHost),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, bounds) {
            final compact =
                bounds.maxWidth < MediaQuery.textScalerOf(context).scale(325);
            return DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    for (final filter in _HostFilter.values)
                      Expanded(
                        flex: filter == _HostFilter.favorites
                            ? 13
                            : filter == _HostFilter.all
                            ? 7
                            : 10,
                        child: Semantics(
                          selected: filter == _filter,
                          button: true,
                          child: Material(
                            color: filter == _filter
                                ? colors.surface
                                : Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                              side: BorderSide(
                                color: filter == _filter
                                    ? colors.outlineVariant
                                    : Colors.transparent,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => setState(() => _filter = filter),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 40,
                                ),
                                child: DefaultTextStyle(
                                  style: theme.textTheme.labelLarge!.copyWith(
                                    fontWeight: filter == _filter
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: filter == _filter
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (!compact &&
                                          filter != _HostFilter.all) ...[
                                        Icon(
                                          filter == _HostFilter.favorites
                                              ? Icons.star_border_rounded
                                              : Icons.history,
                                          size: 17,
                                          color: filter == _filter
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 5),
                                      ],
                                      Flexible(
                                        child: Text(switch (filter) {
                                          _HostFilter.all => l10n.all,
                                          _HostFilter.favorites =>
                                            l10n.favorites,
                                          _HostFilter.recent => l10n.recent,
                                        }, textAlign: TextAlign.center),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _groupHeader(String name, int count) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final collapsed = _collapsed.contains(name);
    return Semantics(
      button: true,
      expanded: !collapsed,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() {
          if (!_collapsed.add(name)) _collapsed.remove(name);
        }),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                collapsed ? Icons.chevron_right : Icons.expand_more,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name.isEmpty ? l10n.ungrouped : name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$count',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 324),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HostIllustration(),
          const SizedBox(height: 18),
          Text(
            l10n.noHosts,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.55,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.noHostsHelp,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 15,
              height: 1.45,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: 224,
            child: FilledButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: Text(l10n.newHost),
            ),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => importSshHosts(context),
            icon: const Icon(Icons.file_upload_outlined, size: 19),
            label: Text(l10n.importSshHosts),
          ),
        ],
      ),
    );
  }
}

class _Launchers extends StatelessWidget {
  const _Launchers({
    required this.onLocal,
    required this.onLinux,
    required this.compact,
  });
  final bool compact;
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
      final labels = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: compact ? 14 : 15,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      );
      return Card(
        clipBehavior: Clip.antiAlias,
        color: Color.alphaBlend(color.withValues(alpha: .045), colors.surface),
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 14,
                vertical: 12,
              ),
              child: compact
                  ? Row(
                      children: [
                        Icon(icon, color: color, size: 23),
                        const SizedBox(width: 9),
                        Expanded(child: labels),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(icon, size: 24, color: color),
                            const Spacer(),
                            Icon(
                              Icons.arrow_outward_rounded,
                              size: 17,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        labels,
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
          ? const Color(0xFFFFA376)
          : const Color(0xFFC04A13),
      l10n.linuxEnv,
      l10n.ubuntuLabel,
      onLinux,
    );
    // The proot Ubuntu environment only makes sense on Android phones;
    // desktop users already have a native shell (the local terminal tile).
    if (isDesktopPlatform) return local;
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth < MediaQuery.textScalerOf(context).scale(260)) {
          return Column(children: [local, const SizedBox(height: 10), linux]);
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
