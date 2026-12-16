import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Ubuntu?'),
        content: const Text(
          'This deletes the embedded Ubuntu rootfs from \$HOME/linux. '
          'SSH hosts and keys are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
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
          SnackBar(content: Text('Remove failed: $e')),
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
        final ready = env.isReady;
        final installing = env.status == LinuxEnvStatus.installing || _busy;
        final cs = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Linux env'),
            actions: [
              if (ready)
                IconButton(
                  tooltip: 'Remove Ubuntu',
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
                          'Ubuntu · embedded',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Run Ubuntu inside Nabby with a private proot environment '
                      '(same idea as Termux `proot-distro login ubuntu`). '
                      'Files live under \$HOME/linux. SSH sessions stay separate.',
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
                      child: const Text('Cancel'),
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
                  label: const Text('Open Linux env'),
                )
              else
                FilledButton.icon(
                  onPressed: installing ? null : _install,
                  icon: const Icon(Icons.download),
                  label: Text(
                    installing ? 'Installing…' : 'Install Ubuntu library',
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'proot is bundled with the app. First install only downloads '
                'the Ubuntu rootfs into \$HOME/linux (~200–400 MB). Cached '
                'downloads resume and keep their checkmarks. SSH is untouched.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.outline,
                    ),
              ),
              const SizedBox(height: 28),
              Text(
                'Tips',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              const _Tip(
                'Use Local Terminal for a quick Android shell without Ubuntu.',
              ),
              const _Tip(
                'Linux env keeps packages and files after you close the tab.',
              ),
              const _Tip(
                'Need apt packages? Open Linux env, then run apt update && apt install …',
              ),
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
          'Requirements',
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
    final (icon, label, color) = switch (env.status) {
      LinuxEnvStatus.ready => (
          Icons.check_circle,
          'Ubuntu ready${env.abi != null ? ' · ${env.abi}' : ''}',
          Colors.green,
        ),
      LinuxEnvStatus.installing => (
          Icons.downloading,
          'Installing…',
          Colors.amber,
        ),
      LinuxEnvStatus.failed => (Icons.error_outline, 'Setup failed', Colors.red),
      LinuxEnvStatus.checking => (
          Icons.hourglass_empty,
          'Checking…',
          Colors.grey,
        ),
      LinuxEnvStatus.missing => (
          Icons.cloud_download_outlined,
          'Not installed',
          Colors.orange,
        ),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label),
      subtitle: Text(
        env.isReady
            ? 'Stored in \$HOME/linux · tap Open for proot-distro login ubuntu'
            : 'Install once (resumable). SSH is never modified.',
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
