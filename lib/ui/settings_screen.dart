import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/profile.dart';
import '../services/app_lock.dart';
import '../services/backup_keys.dart';
import '../services/color_schemes.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../services/tabby_import.dart';
import '../services/updates.dart';
import 'color_choices.dart';
import 'dialogs.dart';
import 'linux_env_screen.dart';
import 'scheme_picker.dart';

const accentColors = [
  0xFF4E9AF1,
  0xFF00B8D4,
  0xFF26A69A,
  0xFF66BB6A,
  0xFFFFB300,
  0xFFFF7043,
  0xFFEC407A,
  0xFFAB47BC,
  0xFF7E57C2,
];

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _section(BuildContext context, String label, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: children),
          ),
        ),
      ],
    );
  }

  static Future<void> importTabby(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    try {
      final f = await FilePicker.pickFile();
      if (f == null) return;
      final text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      final profiles = TabbyImport.parse(text);
      if (profiles.isEmpty) {
        toast(l10n.noSshProfilesFound);
        return;
      }
      var added = 0;
      for (final p in profiles) {
        final dup = store.profiles.any(
          (e) => e.host == p.host && e.port == p.port && e.user == p.user && e.name == p.name,
        );
        if (dup) continue;
        await store.saveProfile(p);
        added++;
      }
      toast(
        [
          l10n.importedProfiles(added),
          l10n.passwordsAndKeysAgain,
          ...TabbyImport.lastWarnings,
        ].join(' '),
      );
    } catch (e) {
      toast(l10n.importFailed('$e'));
    }
  }

  Future<void> _export(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    final settings = context.read<AppSettings>();
    final options = await _askExportOptions(context);
    if (options == null) return;
    final data = <String, dynamic>{
      'app': 'nabby',
      'version': 1,
      'profiles': store.profiles.map((p) => p.toJson()).toList(),
      // Flat map for older app versions, grouped map for the current model.
      'knownHosts': {
        for (final e in store.knownHosts.entries)
          if (e.value.isNotEmpty) e.key: '${e.value.keys.first} ${e.value.values.first}',
      },
      'knownHostsByType': store.knownHosts,
      'settings': settings.toJson(),
    };
    try {
      if (options.includeKeys) {
        final keys = <Map<String, dynamic>>[];
        for (final k in store.keys) {
          final pem = await store.keyPem(k.id);
          if (pem == null || pem.isEmpty) continue;
          keys.add({
            'meta': k.toJson(),
            'pem': pem,
            'passphrase': await store.keyPassphrase(k.id),
          });
        }
        data['keysEncrypted'] =
            BackupKeys.encrypt({'keys': keys}, options.passphrase!);
        data['version'] = 2;
      }
      final bytes = Uint8List.fromList(
          utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
      final uri = await FilePicker.saveFile(
        fileName: 'nabby-backup.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (uri != null) {
        toast(options.includeKeys
            ? l10n.backupSavedWithKeys(store.keys.length)
            : l10n.backupSaved);
      }
    } catch (e) {
      toast(l10n.exportFailed('$e'));
    }
  }

  Future<({bool includeKeys, String? passphrase})?> _askExportOptions(
      BuildContext context) async {
    var include = false;
    final pass = TextEditingController();
    final repeat = TextEditingController();
    final result = await showDialog<({bool includeKeys, String? passphrase})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final l10n = AppLocalizations.of(ctx);
          final valid = !include ||
              (pass.text.length >= 8 && pass.text == repeat.text);
          return AlertDialog(
            title: Text(l10n.exportBackupTitle),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l10n.exportBackupHelp),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: include,
                  onChanged: (v) => setState(() => include = v ?? false),
                  title: Text(l10n.includePrivateKeys),
                  subtitle: Text(l10n.includePrivateKeysSubtitle),
                ),
                if (include) ...[
                  TextField(
                    controller: pass,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: l10n.backupPassphraseMin),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: repeat,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: l10n.repeatPassphrase),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.passphraseWarning,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ],
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
              FilledButton(
                onPressed: valid
                    ? () => Navigator.pop(ctx,
                        (includeKeys: include, passphrase: include ? pass.text : null))
                    : null,
                child: Text(l10n.export),
              ),
            ],
          );
        },
      ),
    );
    pass.dispose();
    repeat.dispose();
    return result;
  }

  Future<String?> _askPassphrase(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.backupPassphrase),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: l10n.passphrase),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l10n.restore)),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  Future<void> _restore(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final store = context.read<Store>();
    final settings = context.read<AppSettings>();
    final f = await FilePicker.pickFile();
    if (f == null) return;
    try {
      final j = jsonDecode(utf8.decode(await f.readAsBytes())) as Map<String, dynamic>;
      if (j['app'] != 'nabby') throw const FormatException('Not a Nabby backup');
      final version = j['version'];
      if (version is int && version > 2) {
        throw FormatException('Backup version $version is newer than this app supports');
      }

      // Decrypt the key bundle first (before changing anything) so a wrong
      // passphrase aborts the restore cleanly.
      Map<String, dynamic>? keyPayload;
      final keysBlob = j['keysEncrypted'];
      if (keysBlob is Map) {
        if (!context.mounted) return;
        final passphrase = await _askPassphrase(context);
        if (passphrase == null) return;
        try {
          keyPayload =
              BackupKeys.decrypt(Map<String, dynamic>.from(keysBlob), passphrase);
        } catch (_) {
          toast(l10n.wrongPassphrase);
          return;
        }
      }

      // Parse and validate everything before touching stored data.
      final incoming = <SshProfile>[];
      for (final raw in (j['profiles'] as List? ?? [])) {
        if (raw is! Map) continue;
        try {
          incoming.add(SshProfile.fromJson(Map<String, dynamic>.from(raw)));
        } catch (_) {
          // Skip malformed entries instead of aborting the whole restore.
        }
      }
      final backupHosts = <String, Map<String, String>>{};
      void addHost(String host, String type, String fp) {
        if (fp.isEmpty) return;
        (backupHosts[host] ??= {})[Store.normalizeHostKeyType(type)] = fp;
      }

      final typedHosts = j['knownHostsByType'];
      if (typedHosts is Map) {
        typedHosts.forEach((k, v) {
          if (k is! String || v is! Map) return;
          v.forEach((t, fp) {
            if (t is String && fp is String) addHost(k, t, fp);
          });
        });
      } else {
        (j['knownHosts'] as Map?)?.forEach((k, v) {
          if (k is! String || v is! String) return;
          final space = v.indexOf(' ');
          if (space > 0) addHost(k, v.substring(0, space), v.substring(space + 1));
        });
      }

      var restoredKeys = 0, skippedKeys = 0;
      for (final raw in (keyPayload?['keys'] as List? ?? [])) {
        if (raw is! Map) continue;
        final meta = raw['meta'];
        final pem = raw['pem'];
        if (meta is! Map || pem is! String || pem.isEmpty) continue;
        final k = StoredKey.fromJson(Map<String, dynamic>.from(meta));
        if (store.keyById(k.id) != null ||
            (k.publicKey.isNotEmpty &&
                store.keys.any((e) => e.publicKey == k.publicKey))) {
          skippedKeys++;
          continue;
        }
        await store.saveKey(
          k,
          pem: pem,
          passphrase: raw['passphrase'] is String ? raw['passphrase'] as String : null,
        );
        restoredKeys++;
      }

      var added = 0, updated = 0, skipped = 0, keyless = 0;
      for (final p in incoming) {
        if (p.keyId != null && store.keyById(p.keyId) == null) {
          p.keyId = null;
          keyless++;
        }
        final existing = store.profileById(p.id);
        if (existing != null) {
          await store.saveProfile(p);
          updated++;
          continue;
        }
        final sameConnection = store.profiles
            .where((e) => e.host == p.host && e.port == p.port && e.user == p.user)
            .firstOrNull;
        if (sameConnection != null) {
          skipped++;
          continue;
        }
        await store.saveProfile(p);
        added++;
      }

      var replacedHosts = 0;
      final conflicts = backupHosts.entries.where((e) {
        final existing = store.knownHosts[e.key];
        return existing != null && jsonEncode(existing) != jsonEncode(e.value);
      }).toList();
      var replaceHosts = false;
      if (conflicts.isNotEmpty) {
        replaceHosts = await confirm(l10n.hostKeyConflictsTitle,
            l10n.hostKeyConflictsMessage(conflicts.length),
            ok: l10n.replace);
      }
      for (final e in backupHosts.entries) {
        final exists = store.knownHosts.containsKey(e.key);
        if (exists && !replaceHosts) continue;
        for (final t in e.value.entries) {
          await store.setKnownHost(e.key, t.key, t.value);
        }
        if (exists) replacedHosts++;
      }

      final backupSettings = j['settings'];
      if (backupSettings is Map) {
        await settings.applyBackup(Map<String, dynamic>.from(backupSettings));
      }

      final parts = [
        if (restoredKeys > 0) l10n.keysRestored(restoredKeys),
        if (skippedKeys > 0) l10n.keysAlreadyPresent(skippedKeys),
        if (added > 0) l10n.addedCount(added),
        if (updated > 0) l10n.updatedCount(updated),
        if (skipped > 0) l10n.skippedDuplicateCount(skipped),
        if (keyless > 0) l10n.needKeyCount(keyless),
        if (replacedHosts > 0) l10n.hostKeysReplacedCount(replacedHosts),
      ];
      toast(l10n.restoreDone(parts.isEmpty ? l10n.nothingNew : parts.join(', ')));
    } catch (e) {
      toast(l10n.restoreFailed('$e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppSettings>();
    final store = context.watch<Store>();
    final lock = context.watch<AppLock>();
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 48),
            children: [
              _section(context, l10n.appearance, [
                ListTile(
                  leading: const Icon(Icons.translate),
                  title: Text(l10n.language),
                  subtitle: DropdownButton<String>(
                    isExpanded: true,
                    isDense: true,
                    value: s.locale,
                    underline: const SizedBox(),
                    items: [
                      DropdownMenuItem(value: 'system', child: Text(l10n.languageSystem)),
                      const DropdownMenuItem(value: 'en', child: Text('English')),
                      const DropdownMenuItem(value: 'ar', child: Text('العربية')),
                    ],
                    onChanged: (v) => s.update((x) => x.locale = v ?? 'system'),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final option in [
                        (ThemeMode.dark, l10n.dark, Icons.dark_mode_outlined),
                        (ThemeMode.light, l10n.light, Icons.light_mode_outlined),
                        (ThemeMode.system, l10n.system, Icons.brightness_auto_outlined),
                      ])
                        ChoiceChip(
                          avatar: Icon(option.$3, size: 18),
                          label: Text(option.$2),
                          selected: s.themeMode == option.$1,
                          showCheckmark: false,
                          onSelected: (_) => s.update((x) => x.themeMode = option.$1),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ColorChoices(
                  colors: accentColors,
                  selected: s.accentColor,
                  label: l10n.accentColor,
                  onSelected: (color) => s.update((x) => x.accentColor = color!),
                ),
                ListTile(
                  title: Text(l10n.terminalColorScheme),
                  subtitle: Text(
                    '${s.colorScheme}  ·  ${l10n.schemesAvailable(ColorSchemes.all.length)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final name = await pickScheme(context, s.colorScheme);
                    if (name != null) s.update((x) => x.colorScheme = name);
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SchemePreview(scheme: ColorSchemes.byName(s.colorScheme)),
                ),
                ListTile(
                  title: Text(l10n.fontSize),
                  subtitle: Slider(
                    min: 6,
                    max: 32,
                    divisions: 26,
                    value: s.fontSize.clamp(6, 32),
                    label: '${s.fontSize.round()}',
                    onChanged: (v) => s.update((x) => x.fontSize = v.roundToDouble()),
                  ),
                  trailing: Text('${s.fontSize.round()}'),
                ),
                ListTile(
                  title: Text(l10n.font),
                  subtitle: DropdownButton<String>(
                    isExpanded: true,
                    isDense: true,
                    value: s.fontFamily,
                    underline: const SizedBox(),
                    items: [
                      const DropdownMenuItem(
                        value: 'SourceCodePro',
                        child: Text('Source Code Pro'),
                      ),
                      DropdownMenuItem(value: 'monospace', child: Text(l10n.systemMonospace)),
                    ],
                    onChanged: (v) => s.update((x) => x.fontFamily = v!),
                  ),
                ),
                ListTile(
                  title: Text(l10n.cursor),
                  subtitle: DropdownButton<String>(
                    isExpanded: true,
                    isDense: true,
                    value: s.cursor,
                    underline: const SizedBox(),
                    items: [
                      DropdownMenuItem(value: 'block', child: Text(l10n.cursorBlock)),
                      DropdownMenuItem(value: 'underline', child: Text(l10n.cursorUnderline)),
                      DropdownMenuItem(value: 'bar', child: Text(l10n.cursorBar)),
                    ],
                    onChanged: (v) => s.update((x) => x.cursor = v!),
                  ),
                ),
              ]),
              _section(context, l10n.terminal, [
                ListTile(
                  title: Text(l10n.linuxEnv),
                  subtitle: Text(l10n.linuxEnvSubtitle),
                  leading: const Icon(Icons.layers_outlined),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute(builder: (_) => const LinuxEnvScreen())),
                ),
                SwitchListTile(
                  title: Text(l10n.extraKeysBar),
                  subtitle: Text(l10n.extraKeysBarSubtitle),
                  value: s.showExtraKeys,
                  onChanged: (v) => s.update((x) => x.showExtraKeys = v),
                ),
                SwitchListTile(
                  title: Text(l10n.keepScreenOn),
                  value: s.keepScreenOn,
                  onChanged: (v) => s.update((x) => x.keepScreenOn = v),
                ),
                SwitchListTile(
                  title: Text(l10n.vibrateOnBell),
                  value: s.vibrateOnBell,
                  onChanged: (v) => s.update((x) => x.vibrateOnBell = v),
                ),
                SwitchListTile(
                  title: Text(l10n.warnOnMultilinePaste),
                  value: s.warnOnMultilinePaste,
                  onChanged: (v) => s.update((x) => x.warnOnMultilinePaste = v),
                ),
                SwitchListTile(
                  title: Text(l10n.confirmCloseTabs),
                  value: s.confirmClose,
                  onChanged: (v) => s.update((x) => x.confirmClose = v),
                ),
                ListTile(
                  title: Text(l10n.scrollbackLines),
                  trailing: DropdownButton<int>(
                    value: s.scrollback,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 1000, child: Text('1,000')),
                      DropdownMenuItem(value: 5000, child: Text('5,000')),
                      DropdownMenuItem(value: 10000, child: Text('10,000')),
                      DropdownMenuItem(value: 25000, child: Text('25,000')),
                      DropdownMenuItem(value: 50000, child: Text('50,000')),
                    ],
                    onChanged: (v) => s.update((x) => x.scrollback = v!),
                  ),
                ),
              ]),
              _section(context, l10n.connection, [
                SwitchListTile(
                  title: Text(l10n.stayConnectedInBackground),
                  subtitle: Text(l10n.stayConnectedInBackgroundSubtitle),
                  value: s.backgroundService,
                  onChanged: (v) => s.update((x) => x.backgroundService = v),
                ),
                ListTile(
                  title: Text(l10n.knownHosts),
                  subtitle: Text(l10n.savedHostKeys(store.knownHosts.length)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const _KnownHostsScreen()),
                  ),
                ),
              ]),
              _section(context, l10n.security, [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline),
                  title: Text(l10n.appLock),
                  subtitle: Text(lock.supported ? l10n.appLockSubtitle : l10n.appLockUnsupported),
                  value: lock.enabled,
                  onChanged: !lock.supported
                      ? null
                      : (v) async {
                          if (v) {
                            final ok = await lock.authenticate(reason: l10n.confirmItIsYou);
                            if (ok) await lock.setEnabled(true);
                          } else {
                            await lock.setEnabled(false);
                          }
                        },
                ),
              ]),
              _section(context, l10n.data, [
                ListTile(
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: Text(l10n.importFromTabby),
                  subtitle: Text(l10n.importFromTabbySubtitle),
                  onTap: () => importTabby(context),
                ),
                ListTile(
                  leading: const Icon(Icons.save_alt),
                  title: Text(l10n.exportBackup),
                  subtitle: Text(l10n.exportBackupSubtitle),
                  onTap: () => _export(context),
                ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: Text(l10n.restoreBackup),
                  onTap: () => _restore(context),
                ),
              ]),
              _section(context, l10n.about, [
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (ctx, snap) => ListTile(
                    leading: const Icon(Icons.terminal),
                    title: Text('${l10n.appName} ${snap.data?.version ?? ''}'),
                    subtitle: Text(
                      '${l10n.aboutDescription}\n'
                      'Edit BY Black Ring Security',
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: Text(l10n.checkForUpdates),
                  onTap: () => Updates.check(manual: true),
                ),
                ListTile(
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(l10n.openSourceLicenses),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: l10n.appName,
                    applicationLegalese: 'Edit BY Black Ring Security\nMIT License',
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _KnownHostsScreen extends StatelessWidget {
  const _KnownHostsScreen();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final store = context.watch<Store>();
    final entries = store.knownHosts.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.knownHosts)),
      body: entries.isEmpty
          ? Center(child: Text(l10n.noSavedHostKeys))
          : ListView(
              children: [
                for (final e in entries)
                  ListTile(
                    title: Text(e.key),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final t in e.value.entries)
                          Text('${t.key}  ${t.value}',
                              style: const TextStyle(
                                  fontFamily: 'SourceCodePro', fontSize: 11)),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      onSelected: (v) async {
                        if (v == 'all') {
                          if (await confirm(l10n.forgetHostKeyTitle,
                              l10n.forgetAllHostKeysConfirm(e.key),
                              ok: l10n.forget)) {
                            await store.removeKnownHost(e.key);
                          }
                        } else {
                          if (await confirm(l10n.forgetHostKeyTitle,
                              l10n.forgetHostKeyConfirm(v, e.key),
                              ok: l10n.forget)) {
                            await store.removeKnownHost(e.key, type: v);
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        for (final t in e.value.keys)
                          PopupMenuItem(value: t, child: Text(l10n.forgetKey(t))),
                        PopupMenuItem(value: 'all', child: Text(l10n.forgetAll)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
