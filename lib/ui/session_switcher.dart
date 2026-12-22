import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/session.dart';
import '../services/settings.dart';
import 'dialogs.dart';

extension SessionStatus on SessionState {
  Color color(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return switch (this) {
      SessionState.connected =>
        dark ? const Color(0xFF51D6AD) : const Color(0xFF087A58),
      SessionState.connecting =>
        dark ? const Color(0xFFFFCA6A) : const Color(0xFF965800),
      SessionState.disconnected => colors.outline,
      SessionState.failed => colors.error,
    };
  }

  String label(AppLocalizations l10n) => switch (this) {
    SessionState.connected => l10n.connected,
    SessionState.connecting => l10n.connecting,
    SessionState.disconnected => l10n.disconnected,
    SessionState.failed => l10n.connectionFailed,
  };
}

class SessionIcon extends StatelessWidget {
  const SessionIcon(this.tab, {super.key});

  final SessionTab tab;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      children: [
        SizedBox.square(
          dimension: 36,
          child: Icon(
            tab is SftpSession
                ? Icons.folder_open_rounded
                : Icons.terminal_rounded,
            color: cs.primary,
            size: 26,
          ),
        ),
        PositionedDirectional(
          bottom: 1,
          end: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tab.state.color(cs),
              border: Border.all(color: cs.surface, width: 2),
            ),
            child: const SizedBox.square(dimension: 13),
          ),
        ),
      ],
    );
  }
}

Future<bool> canCloseTab(BuildContext context, SessionTab tab) async {
  final l10n = AppLocalizations.of(context);
  if (tab is SftpSession && tab.transferring) {
    return confirm(
      l10n.closeTab,
      l10n.transferInProgress,
      ok: l10n.close,
      destructive: true,
    );
  }
  if (context.read<AppSettings>().confirmClose &&
      tab.state == SessionState.connected) {
    return confirm(
      l10n.closeTab,
      l10n.disconnectFrom(tab.profile.displayName),
      ok: l10n.close,
    );
  }
  return true;
}

/// Always one tap back to the most recent tab, even after scrolling many hosts.
class SessionDock extends StatelessWidget {
  const SessionDock({super.key});

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<SessionManager>();
    final tab = manager.active;
    if (tab == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    return Material(
      color: cs.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: l10n.resumeSession,
                      child: InkWell(
                        onTap: () => manager.activate(manager.activeIndex),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                            14,
                            12,
                            8,
                            12,
                          ),
                          child: Row(
                            children: [
                              SessionIcon(tab),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tab.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    Text(
                                      '${l10n.openTabs(manager.sessions.length)} · ${tab.state.label(l10n)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: cs.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 28,
                    child: VerticalDivider(color: cs.outlineVariant),
                  ),
                  IconButton(
                    tooltip: l10n.sessions,
                    onPressed: () => showSessions(context),
                    icon: const Icon(Icons.tab_rounded),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showSessions(BuildContext context) async {
  final manager = context.read<SessionManager>();
  final l10n = AppLocalizations.of(context);
  final choice = await showModalBottomSheet<SessionTab>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: manager,
      builder: (ctx, _) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .75,
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: manager.sessions.length + 2,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return ListTile(
                    title: Text(
                      l10n.sessions,
                      style: theme.textTheme.titleLarge,
                    ),
                    subtitle: Text(l10n.connectedCount(manager.connectedCount)),
                  );
                }
                if (i > manager.sessions.length) {
                  return ListTile(
                    textColor: cs.error,
                    iconColor: cs.error,
                    leading: const Icon(Icons.power_settings_new_rounded),
                    title: Text(l10n.disconnectAll),
                    onTap: manager.sessions.isEmpty
                        ? null
                        : () async {
                            if (!await confirm(
                              l10n.disconnectAll,
                              l10n.disconnectAllConfirm,
                              ok: l10n.disconnectAll,
                              destructive: true,
                            )) {
                              return;
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            await manager.closeAll();
                          },
                  );
                }
                final tab = manager.sessions[i - 1];
                return ListTile(
                  key: ObjectKey(tab),
                  selected: tab == manager.active,
                  selectedTileColor: cs.primary.withValues(alpha: .08),
                  leading: SessionIcon(tab),
                  title: Text(
                    tab.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      tab.state.label(l10n),
                      if (tab is SftpSession && tab.path != null)
                        tab.path!
                      else if (!(tab is InteractiveTerminalSession &&
                          tab.isLocal))
                        tab.profile.address,
                    ].join(' · '),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                  onTap: () => Navigator.pop(ctx, tab),
                  trailing: IconButton(
                    tooltip: l10n.closeTab,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () async {
                      if (!await canCloseTab(ctx, tab)) return;
                      await manager.closeSession(tab);
                      if (manager.sessions.isEmpty && ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                    },
                  ),
                );
              },
            ),
          ),
        );
      },
    ),
  );
  if (choice != null && context.mounted) {
    manager.activate(manager.sessions.indexOf(choice));
  }
}
