import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/session.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'session_switcher.dart';

enum _HostAction { connect, newTab, files, edit, star, copy, duplicate, delete }

class HostTile extends StatelessWidget {
  const HostTile({
    super.key,
    required this.profile,
    required this.recent,
    required this.onConnect,
    required this.onNew,
    required this.onEdit,
  });

  final SshProfile profile;
  final bool recent;
  final VoidCallback onConnect;
  final VoidCallback onNew;
  final VoidCallback onEdit;

  Future<void> _act(BuildContext context, _HostAction action) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    try {
      switch (action) {
        case _HostAction.connect:
          onConnect();
        case _HostAction.newTab:
          onNew();
        case _HostAction.files:
          FocusScope.of(context).unfocus();
          context.read<SessionManager>().openSftp(profile);
        case _HostAction.edit:
          onEdit();
        case _HostAction.star:
          await store.saveProfile(
            profile.copy()..isFavorite = !profile.isFavorite,
          );
        case _HostAction.copy:
          await Clipboard.setData(ClipboardData(text: profile.address));
          toast(l10n.copied);
        case _HostAction.duplicate:
          final copy = SshProfile.fromJson({
            ...profile.toJson(),
            'id': null,
            'name': l10n.hostCopyName(profile.displayName),
            'lastUsed': null,
          });
          await store.saveProfile(copy);
        case _HostAction.delete:
          if (await confirm(
            l10n.deleteHostTitle,
            l10n.deleteHostConfirm(profile.displayName),
            ok: l10n.delete,
            destructive: true,
          )) {
            await store.deleteProfile(profile);
          }
      }
    } catch (error) {
      toast(l10n.failedWithError('$error'));
    }
  }

  String _lastUsed(BuildContext context, DateTime date) {
    final l10n = AppLocalizations.of(context);
    final format = MaterialLocalizations.of(context);
    final local = date.toLocal();
    final today = DateTime.now();
    final day = DateUtils.isSameDay(local, today)
        ? l10n.today
        : DateUtils.isSameDay(
            local,
            DateTime(today.year, today.month, today.day - 1),
          )
        ? l10n.yesterday
        : format.formatShortDate(local);
    final time = format.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return l10n.recentUse('$day · $time');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context);
    final session = context.read<SessionManager>().terminalFor(profile);
    final tag = profile.color == null ? cs.primary : Color(profile.color!);
    final jump = store.profileById(profile.jumpHostId);
    final detail = [
      if (recent && profile.lastUsed != null)
        _lastUsed(context, profile.lastUsed!),
      if (jump != null) l10n.viaHost(jump.displayName),
      if (profile.forwards.isNotEmpty)
        l10n.forwardCount(profile.forwards.length),
    ].join(' · ');
    final status = session?.state;
    final connectLabel = session == null ? l10n.connect : l10n.resumeSession;

    PopupMenuEntry<_HostAction> entry(
      _HostAction action,
      IconData icon,
      String label,
    ) {
      final color = action == _HostAction.delete ? cs.error : null;
      return PopupMenuItem(
        value: action,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color ?? cs.onSurfaceVariant),
            const SizedBox(width: 12),
            Flexible(
              child: Text(label, style: TextStyle(color: color)),
            ),
          ],
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        onTapHint: connectLabel,
        onLongPressHint: l10n.edit,
        child: InkWell(
          onTap: onConnect,
          onLongPress: onEdit,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 2, 12),
            child: Row(
              children: [
                Stack(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tag.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.dns_outlined,
                        size: 22,
                        color: Color.lerp(
                          tag,
                          cs.onSurface,
                          theme.brightness == Brightness.light &&
                                  tag.computeLuminance() > .28
                              ? .46
                              : .12,
                        ),
                      ),
                    ),
                    if (status != null)
                      PositionedDirectional(
                        bottom: 0,
                        end: 0,
                        child: Semantics(
                          label: status.label(l10n),
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: status.color(cs),
                              shape: BoxShape.circle,
                              border: Border.all(color: cs.surface, width: 2),
                            ),
                          ),
                        ),
                      ),
                  ],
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
                              profile.name.isEmpty
                                  ? profile.host
                                  : profile.displayName,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (profile.isFavorite)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 4,
                              ),
                              child: Icon(
                                Icons.star_rounded,
                                size: 17,
                                semanticLabel: l10n.favorites,
                                color: theme.brightness == Brightness.dark
                                    ? const Color(0xFFFFCA6A)
                                    : const Color(0xFFB57400),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        profile.address,
                        textDirection: TextDirection.ltr,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'SourceCodePro',
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      if (detail.isNotEmpty)
                        Text(
                          detail,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.openSftp,
                  color: cs.onSurfaceVariant,
                  icon: const Icon(Icons.folder_open_outlined, size: 22),
                  onPressed: () => _act(context, _HostAction.files),
                ),
                PopupMenuButton<_HostAction>(
                  tooltip: l10n.hostActions(profile.displayName),
                  iconColor: cs.onSurfaceVariant,
                  onSelected: (action) => _act(context, action),
                  itemBuilder: (_) => [
                    entry(
                      _HostAction.connect,
                      Icons.terminal_rounded,
                      connectLabel,
                    ),
                    if (session != null)
                      entry(
                        _HostAction.newTab,
                        Icons.add_box_outlined,
                        l10n.newConnection,
                      ),
                    entry(
                      _HostAction.files,
                      Icons.folder_open_outlined,
                      l10n.openSftp,
                    ),
                    const PopupMenuDivider(),
                    entry(_HostAction.edit, Icons.edit_outlined, l10n.edit),
                    entry(
                      _HostAction.star,
                      profile.isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      profile.isFavorite
                          ? l10n.removeFavorite
                          : l10n.addFavorite,
                    ),
                    entry(
                      _HostAction.copy,
                      Icons.copy_rounded,
                      l10n.copyAddress,
                    ),
                    entry(
                      _HostAction.duplicate,
                      Icons.copy_all_rounded,
                      l10n.duplicate,
                    ),
                    const PopupMenuDivider(),
                    entry(
                      _HostAction.delete,
                      Icons.delete_outline,
                      l10n.delete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
