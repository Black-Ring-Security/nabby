import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/restore_plan.dart';

/// Changes stay local to this dialog until the user accepts the preview.
Future<RestoreOptions?> reviewImport(
  BuildContext context,
  RestorePlan plan, {
  bool tabby = false,
  bool migration = false,
}) {
  final choices = RestoreOptions()..includeSettings = !migration;
  return showDialog<RestoreOptions>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        final l10n = AppLocalizations.of(context);
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final missingJumps = plan.document.unresolvedJumps + plan.missingJumps;
        final needsKey = plan.document.keyLogins + plan.missingKeys;
        Widget choice(
          String title,
          bool value,
          ValueChanged<bool> setValue, {
          String? hint,
          bool warning = false,
        }) => CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: (v) => refresh(() => setValue(v ?? false)),
          title: Text(title, style: theme.textTheme.bodyLarge),
          subtitle: hint == null
              ? null
              : Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: warning ? cs.error : cs.onSurfaceVariant,
                  ),
                ),
        );

        Widget details(String title, List<String> entries) => ExpansionTile(
          dense: true,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          shape: const Border(),
          title: Text(title, style: theme.textTheme.titleSmall),
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 196),
              child: ListView.builder(
                primary: false,
                shrinkWrap: true,
                itemCount: entries.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    entries[i],
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'SourceCodePro',
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

        String describe(SshProfile host) => [
          if (host.name.isNotEmpty) host.name,
          host.address,
          if (host.startupCommand.isNotEmpty) host.startupCommand,
          ...host.forwards.map((forward) => forward.label),
        ].join('\n');

        final summary = [
          if (plan.duplicateHosts > 0)
            l10n.skippedDuplicateCount(plan.duplicateHosts),
          if (plan.duplicateKeys > 0)
            l10n.keysAlreadyPresent(plan.duplicateKeys),
          if (needsKey > 0) l10n.needKeyCount(needsKey),
          if (missingJumps > 0) l10n.importJumpMissing(missingJumps),
          if (plan.document.importWarnings.isNotEmpty)
            l10n.importSourceWarnings,
          if (tabby) l10n.passwordsAndKeysAgain,
          if (migration && !tabby && plan.document.importSource != 'nabby')
            l10n.externalImportSecrets,
        ];
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Text(
                    tabby || migration ? l10n.reviewImport : l10n.reviewRestore,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.reviewHint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (plan.added.isNotEmpty)
                          details(
                            l10n.importNewHosts(plan.added.length),
                            plan.added.map(describe).toList(),
                          ),
                        if (plan.newKeys.isNotEmpty)
                          details(
                            l10n.importKeys(plan.newKeys.length),
                            plan.newKeys.map((k) => k.key.name).toList(),
                          ),
                        if (plan.updated.isNotEmpty) ...[
                          details(
                            l10n.hosts,
                            plan.updated.map(describe).toList(),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 4),
                            child: Text(
                              l10n.chooseImportConflicts,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          choice(
                            l10n.importUpdates(plan.updated.length),
                            choices.updateExisting,
                            (v) {
                              choices.updateExisting = v;
                              if (!v) choices.updateProfileIds.clear();
                            },
                          ),
                          ExpansionTile(
                            dense: true,
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: EdgeInsets.zero,
                            shape: const Border(),
                            title: Text(l10n.hosts),
                            children: [
                              for (final host in plan.updated)
                                CheckboxListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  value:
                                      choices.updateExisting ||
                                      choices.updateProfileIds.contains(
                                        host.id,
                                      ),
                                  onChanged: choices.updateExisting
                                      ? null
                                      : (value) => refresh(() {
                                          if (value == true) {
                                            choices.updateProfileIds.add(
                                              host.id,
                                            );
                                          } else {
                                            choices.updateProfileIds.remove(
                                              host.id,
                                            );
                                          }
                                        }),
                                  title: Text(host.displayName),
                                  subtitle: Text(
                                    host.address,
                                    textDirection: TextDirection.ltr,
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (plan.hostKeyCount > 0)
                          details(l10n.knownHosts, [
                            for (final key in [
                              ...plan.newHostKeys,
                              ...plan.changedHostKeys,
                            ])
                              '${key.host} · ${key.type}\n${key.fingerprint}',
                          ]),
                        if (plan.document.importWarnings.isNotEmpty)
                          details(
                            l10n.importSourceWarnings,
                            plan.document.importWarnings,
                          ),
                        if (summary.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              summary.join('\n'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: missingJumps > 0
                                    ? cs.error
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (plan.document.settings != null)
                          choice(
                            l10n.importPreferences,
                            choices.includeSettings,
                            (value) => choices.includeSettings = value,
                          ),
                        if (plan.commandCount > 0)
                          choice(
                            l10n.includeCommands(plan.commandCount),
                            choices.includeCommands,
                            (v) => choices.includeCommands = v,
                            hint: l10n.commandsWarning,
                          ),
                        if (plan.newHostKeys.isNotEmpty)
                          choice(
                            l10n.importKnown(plan.newHostKeys.length),
                            choices.includeHostKeys,
                            (v) => choices.includeHostKeys = v,
                            hint: l10n.fingerprintWarning,
                          ),
                        if (plan.changedHostKeys.isNotEmpty)
                          choice(
                            l10n.replaceKnown(plan.changedHostKeys.length),
                            choices.replaceHostKeys,
                            (v) => choices.replaceHostKeys = v,
                            hint: l10n.fingerprintWarning,
                            warning: true,
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(l10n.cancel),
                      ),
                      FilledButton(
                        onPressed: plan.hasChanges(choices)
                            ? () => Navigator.pop(context, choices)
                            : null,
                        child: Text(
                          tabby || migration ? l10n.import : l10n.restore,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
