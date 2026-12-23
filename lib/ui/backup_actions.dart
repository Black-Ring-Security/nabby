import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/backup.dart';
import '../services/import_file.dart';
import '../services/restore_plan.dart';
import '../services/settings.dart';
import '../services/store.dart';
import 'dialogs.dart';
import 'restore_dialog.dart';

Future<void> importProfiles(BuildContext context, {bool tabby = false}) async {
  final l10n = AppLocalizations.of(context);
  final store = context.read<Store>();
  final settings = context.read<AppSettings>();
  var applying = false;
  try {
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;
    final document = await withProgress(
      context,
      l10n.readingFile,
      () async => BackupDocument.read(await readImportFile(file), tabby: tabby),
    );
    if (!context.mounted) return;
    if (tabby && document.profiles.isEmpty) {
      toast(l10n.noSshProfilesFound);
      return;
    }
    var keys = <KeyEntry>[];
    if (document.encryptedKeys != null) {
      final secret = await promptSecret(
        title: l10n.backupPassphrase,
        label: l10n.passphrase,
        offerRemember: false,
      );
      if (secret == null || !context.mounted) return;
      try {
        keys = await withProgress(
          context,
          l10n.keyProcessing,
          () => document.unlock(secret.value),
        );
      } catch (_) {
        toast(l10n.wrongPassphrase);
        return;
      }
    }
    if (!context.mounted) return;
    final plan = RestorePlan(document, store, keys: keys);
    final choices = await reviewImport(context, plan, tabby: tabby);
    if (choices == null || !context.mounted) return;
    applying = true;
    await withProgress(
      context,
      l10n.importingData,
      () => plan.apply(store, settings, choices),
    );
    final fingerprints = plan.hostKeysFor(choices).length;
    final summary = [
      if (plan.newKeys.isNotEmpty) l10n.keysRestored(plan.newKeys.length),
      if (plan.added.isNotEmpty) l10n.addedCount(plan.added.length),
      if (plan.updated.any(choices.updates))
        l10n.updatedCount(plan.updated.where(choices.updates).length),
      if (fingerprints > 0) l10n.importedFingerprints(fingerprints),
      if (choices.includeSettings && document.settings != null)
        l10n.preferencesRestored,
    ];
    toast(
      tabby
          ? l10n.importedProfiles(plan.added.length)
          : l10n.restoreDone(
              summary.isEmpty ? l10n.nothingNew : summary.join(' · '),
            ),
    );
  } on ImportTooLarge catch (error) {
    toast(l10n.fileSizeLimit(error.maxBytes ~/ (1024 * 1024)));
  } catch (_) {
    toast(applying ? l10n.importWriteFailed : l10n.importUnavailable);
  }
}

/// Lets users bring hosts from Tabby, OpenSSH config, Termius-style exports,
/// generic SSH JSON/CSV files, or a pasted address list through one picker.
Future<void> importSshHosts(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final store = context.read<Store>();
  final settings = context.read<AppSettings>();
  var applying = false;
  try {
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;
    final document = await withProgress(
      context,
      l10n.readingFile,
      () async => BackupDocument.readAuto(
        await readImportFile(file),
        fileName: file.name,
      ),
    );
    if (!context.mounted) return;
    if (document.profiles.isEmpty) {
      toast(l10n.noSshProfilesFound);
      return;
    }
    var keys = <KeyEntry>[];
    if (document.encryptedKeys != null) {
      final secret = await promptSecret(
        title: l10n.backupPassphrase,
        label: l10n.passphrase,
        offerRemember: false,
      );
      if (secret == null || !context.mounted) return;
      try {
        keys = await withProgress(
          context,
          l10n.keyProcessing,
          () => document.unlock(secret.value),
        );
      } catch (_) {
        toast(l10n.wrongPassphrase);
        return;
      }
    }
    if (!context.mounted) return;
    final plan = RestorePlan(document, store, keys: keys);
    final choices = await reviewImport(context, plan, migration: true);
    if (choices == null || !context.mounted) return;
    applying = true;
    await withProgress(
      context,
      l10n.importingData,
      () => plan.apply(store, settings, choices),
    );
    final fingerprints = plan.hostKeysFor(choices).length;
    final summary = [
      if (plan.newKeys.isNotEmpty) l10n.keysRestored(plan.newKeys.length),
      if (plan.added.isNotEmpty) l10n.addedCount(plan.added.length),
      if (plan.updated.any(choices.updates))
        l10n.updatedCount(plan.updated.where(choices.updates).length),
      if (fingerprints > 0) l10n.importedFingerprints(fingerprints),
      if (choices.includeSettings && document.settings != null)
        l10n.preferencesRestored,
    ];
    toast(
      l10n.restoreDone(summary.isEmpty ? l10n.nothingNew : summary.join(' · ')),
    );
  } on ImportTooLarge catch (error) {
    toast(l10n.fileSizeLimit(error.maxBytes ~/ (1024 * 1024)));
  } catch (_) {
    toast(applying ? l10n.importWriteFailed : l10n.importUnavailable);
  }
}

Future<void> exportBackup(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final store = context.read<Store>();
  final settings = context.read<AppSettings>();
  final options = await _askExportOptions(context);
  if (options == null || !context.mounted) return;
  try {
    final keyCount = store.keys.length;
    final bytes = await withProgress(
      context,
      l10n.preparingBackup,
      () => BackupDocument.export(
        store,
        settings,
        passphrase: options.passphrase,
      ),
    );
    if (!context.mounted) return;
    final uri = await FilePicker.saveFile(
      fileName: 'nabby-backup.json',
      bytes: bytes,
      mimeType: 'application/json',
    );
    if (uri != null) {
      toast(
        options.includeKeys
            ? l10n.backupSavedWithKeys(keyCount)
            : l10n.backupSaved,
      );
    }
  } catch (_) {
    toast(l10n.exportUnavailable);
  }
}

Future<({bool includeKeys, String? passphrase})?> _askExportOptions(
  BuildContext context,
) async {
  final hasKeys = context.read<Store>().keys.isNotEmpty;
  var include = false;
  var hidden = true;
  var pass = '';
  var repeat = '';
  return showDialog<({bool includeKeys, String? passphrase})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final l10n = AppLocalizations.of(ctx);
        final tooShort = pass.characters.length < 8;
        final mismatch = repeat.isNotEmpty && pass != repeat;
        final valid = !include || (!tooShort && pass == repeat);
        return AlertDialog(
          scrollable: true,
          title: Text(l10n.exportBackupTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.exportBackupHelp),
              if (hasKeys)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: include,
                  onChanged: (v) => setState(() {
                    include = v ?? false;
                    hidden = true;
                    if (!include) pass = repeat = '';
                  }),
                  title: Text(l10n.includePrivateKeys),
                  subtitle: Text(l10n.includePrivateKeysSubtitle),
                ),
              if (include) ...[
                TextFormField(
                  initialValue: pass,
                  textInputAction: TextInputAction.next,
                  obscureText: hidden,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.visiblePassword,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (v) => setState(() => pass = v),
                  decoration: InputDecoration(
                    labelText: l10n.backupPassphraseMin,
                    errorText: tooShort && pass.isNotEmpty
                        ? l10n.backupPassphraseShort
                        : null,
                    errorMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: hidden ? l10n.showPassword : l10n.hidePassword,
                      icon: Icon(
                        hidden ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => hidden = !hidden),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: repeat,
                  obscureText: hidden,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.visiblePassword,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (v) => setState(() => repeat = v),
                  decoration: InputDecoration(
                    labelText: l10n.repeatPassphrase,
                    errorText: mismatch ? l10n.backupPassphraseMismatch : null,
                    errorMaxLines: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.passphraseWarning,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: valid
                  ? () => Navigator.pop(ctx, (
                      includeKeys: include,
                      passphrase: include ? pass : null,
                    ))
                  : null,
              child: Text(l10n.export),
            ),
          ],
        );
      },
    ),
  );
}
