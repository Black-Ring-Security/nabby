import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/app_lock.dart';
import '../services/color_schemes.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../services/updates.dart';
import 'backup_actions.dart';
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

  static Future<void> importTabby(BuildContext context) =>
      importProfiles(context, tabby: true);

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
                          final ok = await lock.authenticate(reason: l10n.confirmItIsYou);
                          if (!ok || !context.mounted) return;
                          try {
                            await lock.setEnabled(v);
                          } catch (_) {
                            toast(l10n.preferencesError);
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
                  onTap: () => exportBackup(context),
                ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: Text(l10n.restoreBackup),
                  onTap: () => importProfiles(context),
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
