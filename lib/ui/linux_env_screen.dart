import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/linux_env.dart';
import '../services/session.dart';
import 'terminal_screen.dart';

/// Setup / status screen for the embedded Ubuntu (Linux env) feature.
class LinuxEnvScreen extends StatefulWidget {
  const LinuxEnvScreen({super.key});

  @override
  State<LinuxEnvScreen> createState() => _LinuxEnvScreenState();
}

class _LinuxEnvScreenState extends State<LinuxEnvScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SessionManager>().linuxEnv.refresh();
    });
  }

  Future<void> _install() async {
    setState(() => _busy = true);
    try {
      await context.read<SessionManager>().linuxEnv.install();
      if (mounted) _open();
    } catch (_) {
      // Error is shown via linuxEnv.error / status.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.removeUbuntuTitle),
        content: Text(l10n.removeUbuntuMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.remove),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<SessionManager>().linuxEnv.uninstall();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.removeFailed('$e'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open() {
    final mgr = context.read<SessionManager>();
    mgr.openLinuxEnv();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const TerminalScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final env = context.watch<SessionManager>().linuxEnv;
    return ListenableBuilder(
      listenable: env,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context);
        final ready = env.isReady;
        final installing = env.status == LinuxEnvStatus.installing || _busy;
        final cs = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.linuxEnv),
            actions: [
              if (ready)
                IconButton(
                  tooltip: l10n.removeUbuntu,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: installing ? null : _uninstall,
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      const Color(0xFFE95420).withValues(alpha: 0.18),
                      cs.surfaceContainerHighest,
                    ],
                  ),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.terminal, color: cs.primary, size: 28),
                        const SizedBox(width: 10),
                        Text(
                          l10n.ubuntuEmbedded,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.linuxEnvDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _StatusTile(env: env),
              if (env.steps.isNotEmpty) ...[
                const SizedBox(height: 12),
                _RequirementsList(steps: env.steps),
              ],
              if (installing) ...[
                const SizedBox(height: 16),
                Text(env.progressLabel),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: env.progress <= 0 || env.progress >= 1
                      ? null
                      : env.progress,
                ),
                if (env.status == LinuxEnvStatus.installing)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: env.cancelInstall,
                      child: Text(l10n.cancel),
                    ),
                  ),
              ],
              if (env.error != null) ...[
                const SizedBox(height: 12),
                Text(
                  env.error!,
                  style: TextStyle(color: cs.error, fontSize: 13),
                ),
              ],
              const SizedBox(height: 24),
              if (ready)
                FilledButton.icon(
                  onPressed: installing ? null : _open,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l10n.openLinuxEnv),
                )
              else
                FilledButton.icon(
                  onPressed: installing ? null : _install,
                  icon: const Icon(Icons.download),
                  label: Text(
                    installing ? l10n.installing : l10n.installUbuntu,
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                l10n.linuxEnvInstallHelp,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.outline,
                    ),
              ),
              const SizedBox(height: 28),
              Text(
                l10n.tips,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              _Tip(l10n.tipLocalTerminal),
              _Tip(l10n.tipLinuxEnvPersists),
              _Tip(l10n.tipAptPackages),
            ],
          ),
        );
      },
    );
  }
}

class _RequirementsList extends StatelessWidget {
  const _RequirementsList({required this.steps});
  final List<LinuxInstallStep> steps;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context).requirements,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 4),
        for (final step in steps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  switch (step.state) {
                    LinuxInstallStepState.done ||
                    LinuxInstallStepState.skipped =>
                      Icons.check_circle,
                    LinuxInstallStepState.running => Icons.downloading,
                    LinuxInstallStepState.failed => Icons.error_outline,
                    LinuxInstallStepState.pending =>
                      Icons.radio_button_unchecked,
                  },
                  size: 20,
                  color: switch (step.state) {
                    LinuxInstallStepState.done ||
                    LinuxInstallStepState.skipped =>
                      Colors.green,
                    LinuxInstallStepState.running => Colors.amber,
                    LinuxInstallStepState.failed => cs.error,
                    LinuxInstallStepState.pending => cs.outline,
                  },
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    step.label,
                    style: TextStyle(
                      color: step.state == LinuxInstallStepState.pending
                          ? cs.onSurfaceVariant
                          : cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.env});
  final LinuxEnvService env;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (icon, label, color) = switch (env.status) {
      LinuxEnvStatus.ready => (
          Icons.check_circle,
          env.abi != null ? '${l10n.ubuntuReady} · ${env.abi}' : l10n.ubuntuReady,
          Colors.green,
        ),
      LinuxEnvStatus.installing => (
          Icons.downloading,
          l10n.installing,
          Colors.amber,
        ),
      LinuxEnvStatus.failed => (Icons.error_outline, l10n.setupFailed, Colors.red),
      LinuxEnvStatus.checking => (
          Icons.hourglass_empty,
          l10n.checking,
          Colors.grey,
        ),
      LinuxEnvStatus.missing => (
          Icons.cloud_download_outlined,
          l10n.notInstalled,
          Colors.orange,
        ),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label),
      subtitle: Text(
        env.isReady
            ? l10n.linuxEnvReadySubtitle
            : l10n.linuxEnvInstallSubtitle,
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.chevron_right,
            size: 18,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(width: 4),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
