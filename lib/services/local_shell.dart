import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import 'interactive_terminal.dart';
import 'linux_env.dart';
import 'settings.dart';

enum LocalShellKind { androidShell, linuxEnv }

/// A Termux-style local terminal tab backed by a real PTY (not SSH).
class LocalTerminalSession extends InteractiveTerminalSession {
  LocalTerminalSession({
    required this.settings,
    required this.kind,
    this.linuxEnv,
  }) : terminal = Terminal(maxLines: settings.scrollback),
       super(
         kind == LocalShellKind.linuxEnv
             ? LinuxEnvService.profile()
             : LinuxEnvService.localShellProfile(),
       ) {
    controller = TerminalController();
    wireTerminal(vibrateOnBell: settings.vibrateOnBell);
    terminal.onOutput = _onInput;
    terminal.onResize = (w, h, pw, ph) {
      _pty?.resize(h, w);
    };
  }

  final AppSettings settings;
  final LocalShellKind kind;
  final LinuxEnvService? linuxEnv;

  @override
  final Terminal terminal;
  @override
  late final TerminalController controller;

  @override
  bool get isLocal => true;

  @override
  List<String> get activeForwards => const [];

  Pty? _pty;
  StreamSubscription? _outSub;
  bool _closed = false;
  bool _connecting = false;
  bool _disposed = false;

  @override
  void notifyListeners() {
    // Terminal callbacks may fire after the tab was disposed.
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  String get title {
    if (remoteTitle?.isNotEmpty == true) return remoteTitle!;
    return profile.displayName;
  }

  void _log(String line) => terminal.write('\x1b[36m$line\x1b[0m\r\n');

  void _onInput(String data) {
    data = applyLatches(data);
    final pty = _pty;
    if (pty == null) {
      if ((state == SessionState.disconnected ||
              state == SessionState.failed) &&
          (data == '\r' || data == '\n')) {
        connect();
      }
      return;
    }
    pty.write(Uint8List.fromList(utf8.encode(data)));
  }

  @override
  Future<void> connect() async {
    if (_closed || _connecting) return;
    _connecting = true;
    try {
      await _teardown();
      if (_closed) return;
      state = SessionState.connecting;
      error = null;
      notifyListeners();
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {},
      );
      if (_closed) return;

      late final String executable;
      late final List<String> arguments;
      String? workingDirectory;
      Map<String, String>? environment;

      if (kind == LocalShellKind.linuxEnv) {
        final env = linuxEnv;
        if (env == null || !env.isReady) {
          throw StateError(
            'Ubuntu is not installed yet. Open Linux env setup first.',
          );
        }
        await env.ensureLaunchReady();
        if (_closed) return;
        final hostEnv = env.prootHostEnv();
        final argv = env.loginArgv();
        executable = argv.first;
        arguments = argv.skip(1).toList();
        workingDirectory = env.homeDir.path;
        environment = {
          ...hostEnv,
          'TERM': profile.term.isEmpty ? 'xterm-256color' : profile.term,
        };
        _log('● Linux env · Ubuntu (proot)');
        _log('  HOME=~');
        _log('  proot: ${env.prootBin.uri.pathSegments.last}');
        _log(
          '  loader: ${File(hostEnv['PROOT_LOADER']!).uri.pathSegments.last}',
        );
        _log('  equivalent to: proot-distro login ubuntu');
      } else {
        executable = Platform.isAndroid
            ? '/system/bin/sh'
            : (Platform.environment['SHELL'] ?? 'bash');
        // Android: sandboxed app $HOME with a ~ prompt. Desktop keeps the
        // user's real HOME (and their shell startup files) untouched.
        final String home;
        if (Platform.isAndroid) {
          if (linuxEnv?.homePath == null) {
            await linuxEnv?.refresh();
          }
          if (_closed) return;
          home = linuxEnv?.homePath ?? Directory.systemTemp.path;
        } else {
          home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
        }
        arguments = Platform.isAndroid
            ? [
                '-c',
                'cd "\$HOME" 2>/dev/null; export PS1=\'~ \$ \'; exec /system/bin/sh',
              ]
            : const [];
        workingDirectory = home;
        environment = {
          'TERM': profile.term.isEmpty ? 'xterm-256color' : profile.term,
          'HOME': home,
          if (Platform.isAndroid) 'PS1': '~ \$ ',
          'PATH': Platform.isAndroid
              ? '/system/bin:/system/xbin:/vendor/bin'
              : (Platform.environment['PATH'] ?? '/usr/bin:/bin'),
        };
        _log('● Local Terminal');
        _log('  shell: $executable');
        _log('  HOME=~');
      }

      if (_closed) return;
      final pty = Pty.start(
        executable,
        arguments: arguments,
        workingDirectory: workingDirectory,
        environment: environment,
        columns: terminal.viewWidth.clamp(20, 500),
        rows: terminal.viewHeight.clamp(5, 200),
      );
      _pty = pty;
      _outSub = pty.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(terminal.write);

      state = SessionState.connected;
      notifyListeners();

      pty.exitCode.then((code) {
        // A newer pty (or teardown) replaced this one: leave its state alone.
        if (!identical(_pty, pty)) return;
        _pty = null;
        _outSub = null;
        if (_closed) return;
        state = SessionState.disconnected;
        terminal.write('\r\n\x1b[33m● Session closed (exit $code)\x1b[0m\r\n');
        terminal.write('\x1b[36mPress Enter to restart\x1b[0m\r\n');
        notifyListeners();
      });
    } catch (e) {
      if (!_closed) {
        error = e.toString();
        state = SessionState.failed;
        terminal.write('\r\n\x1b[31m✖ ${error!}\x1b[0m\r\n');
        terminal.write('\x1b[36mPress Enter to retry\x1b[0m\r\n');
      }
      await _teardown();
      notifyListeners();
    } finally {
      _connecting = false;
    }
  }

  Future<void> _teardown() async {
    final sub = _outSub;
    _outSub = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    final pty = _pty;
    _pty = null;
    if (pty == null) return;
    // Ask nicely, then force it: proot children do not always die on TERM.
    try {
      pty.kill(ProcessSignal.sigterm);
    } catch (_) {}
    try {
      await pty.exitCode.timeout(const Duration(seconds: 2));
      return;
    } on TimeoutException {
      // fall through to SIGKILL
    } catch (_) {}
    try {
      pty.kill(ProcessSignal.sigkill);
    } catch (_) {}
    try {
      await pty.exitCode.timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _teardown();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}
