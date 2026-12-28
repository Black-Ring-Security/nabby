import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/session.dart';
import '../home_screen.dart';
import '../keys_screen.dart';
import '../session_switcher.dart';
import '../settings_screen.dart';
import '../terminal_screen.dart';
import 'desktop_tokens.dart';

enum _DesktopSection { hosts, keys, settings }

class _OpenLocalIntent extends Intent {
  const _OpenLocalIntent();
}

class _OpenSettingsIntent extends Intent {
  const _OpenSettingsIntent();
}

/// Desktop application shell: fixed sidebar (navigation + open sessions)
/// beside the existing screens, which keep their own page headers and
/// business logic untouched. Android never builds this widget; it uses
/// [Workspace] instead (see main.dart).
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  _DesktopSection _section = _DesktopSection.hosts;
  bool? _userCollapsed;

  void _go(_DesktopSection section) {
    context.read<SessionManager>().showHosts();
    setState(() => _section = section);
  }

  Future<void> _closeTab(SessionTab tab) async {
    if (!await canCloseTab(context, tab)) return;
    if (!mounted) return;
    await context.read<SessionManager>().closeSession(tab);
  }

  Widget _sectionBody() => switch (_section) {
    _DesktopSection.hosts => const HomeScreen(),
    _DesktopSection.keys => const KeysScreen(),
    _DesktopSection.settings => const SettingsScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<SessionManager>();
    return LayoutBuilder(
      builder: (context, bounds) {
        final collapsed =
            _userCollapsed ??
            bounds.maxWidth < DesktopTokens.collapseBreakpoint;
        final showWorkspace =
            manager.workspaceVisible && manager.sessions.isNotEmpty;
        final content = showWorkspace
            ? TerminalScreen(visible: true, onBack: manager.showHosts)
            : _sectionBody();
        return Shortcuts(
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.keyT, control: true, alt: true):
                _OpenLocalIntent(),
            SingleActivator(LogicalKeyboardKey.comma, control: true):
                _OpenSettingsIntent(),
          },
          child: Actions(
            actions: {
              _OpenLocalIntent: CallbackAction<_OpenLocalIntent>(
                onInvoke: (_) {
                  manager.openLocalShell();
                  return null;
                },
              ),
              _OpenSettingsIntent: CallbackAction<_OpenSettingsIntent>(
                onInvoke: (_) {
                  _go(_DesktopSection.settings);
                  return null;
                },
              ),
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: Row(
                  children: [
                    _buildSidebar(collapsed: collapsed),
                    Expanded(child: content),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _logo(ColorScheme cs) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: cs.primary,
      borderRadius: BorderRadius.circular(DesktopTokens.radiusSm),
    ),
    child: Icon(Icons.terminal_rounded, size: 18, color: cs.onPrimary),
  );

  Widget _buildSidebar({required bool collapsed}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final manager = context.watch<SessionManager>();
    final showWorkspace =
        manager.workspaceVisible && manager.sessions.isNotEmpty;

    Widget navRow({
      required IconData icon,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      final ink = InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesktopTokens.radiusMd),
        hoverColor: cs.onSurface.withValues(alpha: 0.06),
        child: Container(
          height: DesktopTokens.navRowHeight,
          decoration: BoxDecoration(
            color: selected
                ? cs.secondaryContainer.withValues(alpha: 0.6)
                : null,
            borderRadius: BorderRadius.circular(DesktopTokens.radiusMd),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : DesktopTokens.spaceMd,
          ),
          child: collapsed
              ? Icon(
                  icon,
                  size: 20,
                  color: selected
                      ? cs.onSecondaryContainer
                      : cs.onSurfaceVariant,
                )
              : Row(
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: selected
                          ? cs.onSecondaryContainer
                          : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: DesktopTokens.spaceMd),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected
                              ? cs.onSecondaryContainer
                              : cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      );
      return collapsed ? Tooltip(message: label, child: ink) : ink;
    }

    Widget sessionRow(int index) {
      final tab = manager.sessions[index];
      final selected = showWorkspace && index == manager.activeIndex;
      final row = InkWell(
        onTap: () => manager.activate(index),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusMd),
        hoverColor: cs.onSurface.withValues(alpha: 0.06),
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: selected
                ? cs.secondaryContainer.withValues(alpha: 0.6)
                : null,
            borderRadius: BorderRadius.circular(DesktopTokens.radiusMd),
          ),
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : DesktopTokens.spaceSm,
          ),
          child: collapsed
              ? Center(child: SessionIcon(tab))
              : Row(
                  children: [
                    SessionIcon(tab),
                    const SizedBox(width: DesktopTokens.spaceSm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tab.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: selected
                                  ? cs.onSecondaryContainer
                                  : cs.onSurface,
                            ),
                          ),
                          Text(
                            tab.state.label(l10n),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      tooltip: l10n.closeTab,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      onPressed: () => _closeTab(tab),
                    ),
                  ],
                ),
        ),
      );
      return collapsed ? Tooltip(message: tab.title, child: row) : row;
    }

    final collapseButton = IconButton(
      tooltip: collapsed ? 'Expand sidebar' : 'Collapse sidebar',
      icon: Icon(
        collapsed ? Icons.chevron_right : Icons.chevron_left,
        size: 18,
      ),
      onPressed: () => setState(() => _userCollapsed = !collapsed),
    );

    return Container(
      key: const ValueKey('desktop-sidebar'),
      width: collapsed
          ? DesktopTokens.sidebarRailWidth
          : DesktopTokens.sidebarWidth,
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(right: BorderSide(color: cs.outlineVariant)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                collapsed ? 0 : DesktopTokens.spaceLg,
                DesktopTokens.spaceLg,
                collapsed ? 0 : DesktopTokens.spaceSm,
                DesktopTokens.spaceMd,
              ),
              child: collapsed
                  ? Center(child: _logo(cs))
                  : Row(
                      children: [
                        _logo(cs),
                        const SizedBox(width: DesktopTokens.spaceMd),
                        const Expanded(
                          child: Text(
                            'Nabby',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        collapseButton,
                      ],
                    ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: collapsed
                    ? DesktopTokens.spaceSm
                    : DesktopTokens.spaceMd,
              ),
              child: Column(
                children: [
                  navRow(
                    icon: Icons.dns_outlined,
                    label: l10n.hosts,
                    selected:
                        !showWorkspace && _section == _DesktopSection.hosts,
                    onTap: () => _go(_DesktopSection.hosts),
                  ),
                  const SizedBox(height: DesktopTokens.spaceXs),
                  navRow(
                    icon: Icons.key,
                    label: l10n.sshKeys,
                    selected:
                        !showWorkspace && _section == _DesktopSection.keys,
                    onTap: () => _go(_DesktopSection.keys),
                  ),
                ],
              ),
            ),
            if (!collapsed && manager.sessions.isNotEmpty) ...[
              const SizedBox(height: DesktopTokens.spaceLg),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesktopTokens.spaceLg,
                ),
                child: Text(
                  l10n.sessions.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: DesktopTokens.spaceSm),
            ],
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.symmetric(
                  horizontal: collapsed
                      ? DesktopTokens.spaceSm
                      : DesktopTokens.spaceMd,
                ),
                itemCount: manager.sessions.length,
                itemBuilder: (_, i) => sessionRow(i),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: EdgeInsets.fromLTRB(
                collapsed ? DesktopTokens.spaceSm : DesktopTokens.spaceMd,
                DesktopTokens.spaceSm,
                collapsed ? DesktopTokens.spaceSm : DesktopTokens.spaceMd,
                DesktopTokens.spaceMd,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  navRow(
                    icon: Icons.settings,
                    label: l10n.settings,
                    selected:
                        !showWorkspace && _section == _DesktopSection.settings,
                    onTap: () => _go(_DesktopSection.settings),
                  ),
                  const SizedBox(height: DesktopTokens.spaceXs),
                  if (collapsed)
                    Column(
                      children: [
                        IconButton(
                          tooltip: l10n.localTerminal,
                          icon: const Icon(Icons.terminal),
                          onPressed: () => manager.openLocalShell(),
                        ),
                        collapseButton,
                      ],
                    )
                  else
                    Row(
                      children: [
                        IconButton(
                          tooltip: l10n.localTerminal,
                          icon: const Icon(Icons.terminal),
                          onPressed: () => manager.openLocalShell(),
                        ),
                        const Spacer(),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
