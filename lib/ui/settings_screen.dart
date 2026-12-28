import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/app_lock.dart';
import '../services/color_schemes.dart';
import '../services/keepalive.dart';
import '../services/platform_info.dart';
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
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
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
          constraints: BoxConstraints(
            maxWidth:
                isDesktopPlatform && MediaQuery.sizeOf(context).width > 760
                ? 1040
                : 720,
          ),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 48),
            children: [
              _section(context, l10n.appearance, [
                _SettingChoice<String>(
                  icon: Icons.translate,
                  title: l10n.language,
                  value: s.locale,
                  choices: {
                    'system': l10n.languageSystem,
                    'en': 'English',
                    'ar': 'العربية',
                  },
                  onChoose: (v) => s.update((x) => x.locale = v),
                ),
                const Divider(indent: 16, endIndent: 16),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final option in [
                        (ThemeMode.dark, l10n.dark, Icons.dark_mode_outlined),
                        (
                          ThemeMode.light,
                          l10n.light,
                          Icons.light_mode_outlined,
                        ),
                        (
                          ThemeMode.system,
                          l10n.system,
                          Icons.brightness_auto_outlined,
                        ),
                      ])
                        ChoiceChip(
                          avatar: Icon(option.$3, size: 18),
                          label: Text(option.$2),
                          selected: s.themeMode == option.$1,
                          showCheckmark: false,
                          onSelected: (_) =>
                              s.update((x) => x.themeMode = option.$1),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(
                    l10n.accentColor,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                ColorChoices(
                  colors: accentColors,
                  selected: s.accentColor,
                  label: l10n.accentColor,
                  onSelected: (color) =>
                      s.update((x) => x.accentColor = color!),
                ),
              ]),
              _section(context, l10n.terminal, [
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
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
                const _TerminalSizePreview(),
                _SettingChoice<String>(
                  icon: Icons.text_fields_rounded,
                  title: l10n.font,
                  value: s.fontFamily,
                  choices: {
                    'SourceCodePro': 'Source Code Pro',
                    'monospace': l10n.systemMonospace,
                  },
                  onChoose: (v) => s.update((x) => x.fontFamily = v),
                ),
                _SettingChoice<String>(
                  icon: Icons.text_format_rounded,
                  title: l10n.cursor,
                  value: s.cursor,
                  choices: {
                    'block': l10n.cursorBlock,
                    'underline': l10n.cursorUnderline,
                    'bar': l10n.cursorBar,
                  },
                  onChoose: (v) => s.update((x) => x.cursor = v),
                ),
                const Divider(indent: 16, endIndent: 16),
                if (!isDesktopPlatform)
                  ListTile(
                    title: Text(l10n.linuxEnv),
                    subtitle: Text(l10n.linuxEnvSubtitle),
                    leading: const Icon(Icons.layers_outlined),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LinuxEnvScreen()),
                    ),
                  ),
                SwitchListTile(
                  title: Text(l10n.extraKeysBar),
                  subtitle: Text(l10n.extraKeysBarSubtitle),
                  value: s.showExtraKeys,
                  onChanged: (v) => s.update((x) => x.showExtraKeys = v),
                ),
                if (!isDesktopPlatform)
                  SwitchListTile(
                    title: Text(l10n.keepScreenOn),
                    value: s.keepScreenOn,
                    onChanged: (v) => s.update((x) => x.keepScreenOn = v),
                  ),
                if (!isDesktopPlatform)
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
                _SettingChoice<int>(
                  icon: Icons.history,
                  title: l10n.scrollbackLines,
                  value: s.scrollback,
                  choices: {
                    // Older backups can contain a valid custom line count.
                    for (final n in ({
                      1000,
                      5000,
                      10000,
                      25000,
                      50000,
                      s.scrollback,
                    }.toList()..sort()))
                      n: NumberFormat.decimalPattern('en').format(n),
                  },
                  onChoose: (v) => s.update((x) => x.scrollback = v),
                ),
              ]),
              _section(context, l10n.connection, [
                if (!isDesktopPlatform)
                  SwitchListTile(
                    title: Text(l10n.stayConnectedInBackground),
                    subtitle: Text(l10n.stayConnectedInBackgroundSubtitle),
                    value: s.backgroundService,
                    onChanged: (v) => s.update((x) => x.backgroundService = v),
                  ),
                if (!isDesktopPlatform)
                  ListTile(
                    leading: const Icon(Icons.battery_alert_outlined),
                    title: Text(l10n.backgroundBatterySettings),
                    subtitle: Text(l10n.backgroundBatterySettingsSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: BackgroundKeepAlive.openBatterySettings,
                  ),
                ListTile(
                  title: Text(l10n.knownHosts),
                  subtitle: Text(l10n.savedHostKeys(store.knownHosts.length)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const _KnownHostsScreen(),
                    ),
                  ),
                ),
              ]),
              _section(context, l10n.security, [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline),
                  title: Text(l10n.appLock),
                  subtitle: Text(
                    lock.supported
                        ? l10n.appLockSubtitle
                        : l10n.appLockUnsupported,
                  ),
                  value: lock.enabled,
                  onChanged: !lock.supported
                      ? null
                      : (v) async {
                          final ok = await lock.authenticate(
                            reason: l10n.confirmItIsYou,
                          );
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
                  title: Text(l10n.importSshHosts),
                  subtitle: Text(l10n.importSshHostsSubtitle),
                  onTap: () => importSshHosts(context),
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
                if (!isDesktopPlatform)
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
                    applicationLegalese:
                        'Edit BY Black Ring Security\nMIT License',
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
    final entries = store.knownHosts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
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
                          Text(
                            '${t.key}  ${t.value}',
                            style: const TextStyle(
                              fontFamily: 'SourceCodePro',
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      onSelected: (v) async {
                        if (!await confirm(
                          l10n.forgetHostKeyTitle,
                          v == 'all'
                              ? l10n.forgetAllHostKeysConfirm(e.key)
                              : l10n.forgetHostKeyConfirm(v, e.key),
                          ok: l10n.forget,
                          destructive: true,
                        )) {
                          return;
                        }
                        try {
                          await store.removeKnownHost(
                            e.key,
                            type: v == 'all' ? null : v,
                          );
                        } catch (_) {
                          toast(l10n.preferencesError);
                        }
                      },
                      itemBuilder: (_) => [
                        for (final t in e.value.keys)
                          PopupMenuItem(
                            value: t,
                            child: Text(l10n.forgetKey(t)),
                          ),
                        PopupMenuItem(
                          value: 'all',
                          child: Text(l10n.forgetAll),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SettingChoice<T extends Object> extends StatelessWidget {
  const _SettingChoice({
    required this.icon,
    required this.title,
    required this.value,
    required this.choices,
    required this.onChoose,
  });

  final IconData icon;
  final String title;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onChoose;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(choices[value] ?? value.toString()),
    trailing: const Icon(Icons.expand_more),
    onTap: () async {
      final selected = await showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 12),
                child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
              ),
              for (final entry in choices.entries)
                ListTile(
                  selected: entry.key == value,
                  title: Text(entry.value),
                  trailing: entry.key == value ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, entry.key),
                ),
            ],
          ),
        ),
      );
      if (context.mounted && selected != null && selected != value) {
        onChoose(selected);
      }
    },
  );
}

class _TerminalSizePreview extends StatefulWidget {
  const _TerminalSizePreview();

  @override
  State<_TerminalSizePreview> createState() => _TerminalSizePreviewState();
}

class _TerminalSizePreviewState extends State<_TerminalSizePreview> {
  double? _draft;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppSettings>();
    final l10n = AppLocalizations.of(context);
    final size = _draft ?? s.fontSize;
    void commit(double next) {
      setState(() => _draft = null);
      s.update((x) => x.fontSize = next.roundToDouble().clamp(6.0, 32.0));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SchemePreview(
            scheme: ColorSchemes.byName(s.colorScheme),
            fontSize: size,
            fontFamily: s.fontFamily,
            cursor: s.cursor,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.fontSize,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Text(
                '${size.round()}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              IconButton(
                tooltip: l10n.smallerFont,
                onPressed: size > 6 ? () => commit(size - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Slider(
                  min: 6,
                  max: 32,
                  divisions: 26,
                  value: size.clamp(6, 32),
                  label: '${size.round()}',
                  onChanged: (v) => setState(() => _draft = v.roundToDouble()),
                  onChangeEnd: commit,
                ),
              ),
              IconButton(
                tooltip: l10n.biggerFont,
                onPressed: size < 32 ? () => commit(size + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
