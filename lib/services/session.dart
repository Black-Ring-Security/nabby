import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/widgets.dart';
import 'package:xterm/xterm.dart';

import '../models/profile.dart';
import 'interactive_terminal.dart';
import 'keepalive.dart';
import 'linux_env.dart';
import 'local_shell.dart';
import 'settings.dart';
import 'ssh_connector.dart';
import 'store.dart';

export 'interactive_terminal.dart'
    show SessionState, SessionTab, InteractiveTerminalSession;

/// One terminal tab: an SSH shell rendered by xterm, plus its port forwards.
class TerminalSession extends InteractiveTerminalSession {
  TerminalSession({
    required SshProfile profile,
    required this.store,
    required this.settings,
  }) : terminal = Terminal(maxLines: settings.scrollback),
       super(profile) {
    controller = TerminalController();
    terminal.onOutput = _onInput;
    terminal.onResize = (w, h, pw, ph) {
      _shell?.resizeTerminal(w, h, pw, ph);
    };
    wireTerminal(vibrateOnBell: settings.vibrateOnBell);
  }

  final Store store;
  final AppSettings settings;
  @override
  final Terminal terminal;
  @override
  late final TerminalController controller;

  @override
  final List<String> activeForwards = [];

  List<SSHClient> _clients = [];
  SSHSession? _shell;
  final List<StreamSubscription> _subs = [];
  final List<ServerSocket> _localServers = [];
  final List<SSHRemoteForward> _remoteForwards = [];
  final List<SSHDynamicForward> _dynamicForwards = [];
  bool _closed = false;

  /// Bumped by every connect/close. Async continuations compare it and bail
  /// out once a newer connection has taken over.
  int _generation = 0;

  /// Connects and teardowns are serialized through these chains so an old
  /// connection is fully released before a new one starts.
  Future<void> _connectTask = Future.value();
  Future<void> _teardownTask = Future.value();

  SSHClient? get client => _clients.isEmpty ? null : _clients.last;
  @override
  String get title =>
      remoteTitle?.isNotEmpty == true ? remoteTitle! : profile.displayName;

  void _log(String line) => terminal.write('\x1b[36m$line\x1b[0m\r\n');

  void _onInput(String data) {
    data = applyLatches(data);
    final shell = _shell;
    if (shell == null) {
      // Enter on a dead session reconnects, like Tabby's "Press any key to reconnect".
      if ((state == SessionState.disconnected ||
              state == SessionState.failed) &&
          (data == '\r' || data == '\n')) {
        connect();
      }
      return;
    }
    shell.write(Uint8List.fromList(utf8.encode(data)));
  }

  @override
  Future<void> connect() {
    if (_closed) return Future.value();
    final gen = ++_generation;
    // Switch the UI immediately, before the async teardown of the previous
    // connection, so overlapping Reconnect/Enter taps share one attempt.
    state = SessionState.connecting;
    error = null;
    notifyListeners();
    return _connectTask = _connectTask
        .catchError((_) {})
        .then((_) => _connectOnce(gen))
        .catchError((_) {});
  }

  Future<void> _connectOnce(int gen) async {
    if (_closed || gen != _generation) return;
    try {
      await _teardown();
      if (_closed || gen != _generation) return;
      final clients = await SshConnector(store).connect(
        profile,
        log: _log,
        onBanner: (b) => terminal.write(b.replaceAll('\n', '\r\n')),
      );
      if (_closed || gen != _generation) {
        for (final c in clients.reversed) {
          await _closeClient(c);
        }
        return;
      }
      _clients = clients;
      final c = clients.last;
      // Let the TerminalView lay out first so the PTY starts at the real size.
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () {},
      );
      if (_closed || gen != _generation) {
        await _teardown();
        return;
      }
      final shell = await c.shell(
        pty: SSHPtyConfig(
          type: profile.term.isEmpty ? 'xterm-256color' : profile.term,
          width: terminal.viewWidth,
          height: terminal.viewHeight,
        ),
      );
      if (_closed || gen != _generation) {
        shell.close();
        await _teardown();
        return;
      }
      _shell = shell;
      shell.resizeTerminal(terminal.viewWidth, terminal.viewHeight);
      _subs.add(
        shell.stdout
            .cast<List<int>>()
            .transform(const Utf8Decoder(allowMalformed: true))
            .listen(terminal.write),
      );
      _subs.add(
        shell.stderr
            .cast<List<int>>()
            .transform(const Utf8Decoder(allowMalformed: true))
            .listen(terminal.write),
      );
      state = SessionState.connected;
      store.touchProfile(profile);
      notifyListeners();

      // Scope the close callbacks to this connection: a stale shell/client
      // must not tear down a session that has since been reconnected.
      shell.done.then(
        (_) => _onClosed(null, gen),
        onError: (Object e) => _onClosed(e, gen),
      );
      c.done.then(
        (_) => _onClosed(null, gen),
        onError: (Object e) => _onClosed(e, gen),
      );

      await _startForwards(profile.forwards, gen);

      if (_closed || gen != _generation) return;
      if (profile.startupCommand.trim().isNotEmpty) {
        for (final line in profile.startupCommand.split('\n')) {
          if (line.trim().isEmpty) continue;
          shell.write(Uint8List.fromList(utf8.encode('$line\r')));
        }
      }
    } catch (e) {
      if (_closed || gen != _generation) {
        await _teardown();
        return;
      }
      error = _describe(e);
      state = SessionState.failed;
      terminal.write('\r\n\x1b[31m✖ ${error!}\x1b[0m\r\n');
      terminal.write('\x1b[36mPress Enter to reconnect\x1b[0m\r\n');
      // Invalidate work still holding this dead connection (e.g. a port
      // forward that is mid-await) before releasing its resources.
      _generation++;
      await _teardown();
      if (gen + 1 == _generation && !_closed) notifyListeners();
    }
  }

  static String _describe(Object e) {
    if (e is SocketException) {
      return 'Connection failed: ${e.osError?.message ?? e.message}';
    }
    if (e is TimeoutException) return 'Connection timed out';
    if (e is SSHAuthFailError) return 'Authentication failed';
    if (e is SSHAuthAbortError) return 'Authentication aborted';
    if (e is SSHHostkeyError) return 'Host key verification failed';
    return e.toString();
  }

  void _onClosed(Object? e, int gen) {
    if (_closed || gen != _generation) return;
    if (state != SessionState.connected) return;
    state = SessionState.disconnected;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      BackgroundKeepAlive.notify(
        'Disconnected from ${profile.displayName}',
        e != null ? _describe(e) : 'The SSH session was closed',
      );
    }
    _shell = null;
    terminal.write(
      '\r\n\x1b[33m● Session closed${e != null ? ': ${_describe(e)}' : ''}\x1b[0m\r\n',
    );
    terminal.write('\x1b[36mPress Enter to reconnect\x1b[0m\r\n');
    // Invalidate async work (port forwards, pending shell setup) that still
    // refers to the dead connection before releasing its resources.
    _generation++;
    activeForwards.clear();
    unawaited(_teardown());
    notifyListeners();
  }

  Future<void> _startForwards(List<PortForward> forwards, int gen) async {
    final c = client;
    if (c == null) return;
    bool live() => !_closed && gen == _generation;
    for (final f in forwards) {
      if (!live()) return;
      try {
        switch (f.type) {
          case ForwardType.local:
            final server = await ServerSocket.bind(f.host, f.port);
            if (!live()) {
              await server.close();
              return;
            }
            _localServers.add(server);
            server.listen((socket) async {
              if (!live()) {
                socket.destroy();
                return;
              }
              try {
                final channel = await c.forwardLocal(
                  f.targetAddress,
                  f.targetPort,
                );
                if (!live()) {
                  channel.destroy();
                  socket.destroy();
                  return;
                }
                channel.stream
                    .cast<List<int>>()
                    .pipe(socket)
                    .catchError((_) {});
                socket.cast<List<int>>().pipe(channel.sink).catchError((_) {});
              } catch (_) {
                socket.destroy();
              }
            });
          case ForwardType.remote:
            final fwd = await c.forwardRemote(host: f.host, port: f.port);
            if (fwd == null) throw Exception('server refused');
            if (!live()) {
              fwd.close();
              return;
            }
            _remoteForwards.add(fwd);
            fwd.connections.listen((channel) async {
              if (!live()) {
                channel.destroy();
                return;
              }
              try {
                final socket = await Socket.connect(
                  f.targetAddress,
                  f.targetPort,
                );
                if (!live()) {
                  socket.destroy();
                  channel.destroy();
                  return;
                }
                channel.stream
                    .cast<List<int>>()
                    .pipe(socket)
                    .catchError((_) {});
                socket.cast<List<int>>().pipe(channel.sink).catchError((_) {});
              } catch (_) {
                channel.destroy();
              }
            });
          case ForwardType.dynamic:
            final fwd = await c.forwardDynamic(
              bindHost: f.host,
              bindPort: f.port,
            );
            if (!live()) {
              await fwd.close();
              return;
            }
            _dynamicForwards.add(fwd);
        }
        activeForwards.add(f.label);
        _log('Forwarding ${f.label}');
      } catch (e) {
        _log('Port forward ${f.label} failed: $e');
      }
    }
    if (live()) notifyListeners();
  }

  /// Adds a port forward at runtime (not saved to the profile).
  @override
  Future<void> addForward(PortForward f) async {
    if (client == null) return;
    await _startForwards([f], _generation);
  }

  Future<void> _closeClient(SSHClient c) async {
    try {
      await c.close();
    } catch (_) {}
  }

  /// Releases the current connection. Calls are serialized, and each list is
  /// snapshotted and cleared synchronously so resources opened by a newer
  /// connection are never touched.
  Future<void> _teardown() {
    return _teardownTask = _teardownTask
        .catchError((_) {})
        .then((_) => _teardownOnce());
  }

  Future<void> _teardownOnce() async {
    final subs = List<StreamSubscription>.of(_subs);
    _subs.clear();
    final servers = List<ServerSocket>.of(_localServers);
    _localServers.clear();
    final remote = List<SSHRemoteForward>.of(_remoteForwards);
    _remoteForwards.clear();
    final dynamics = List<SSHDynamicForward>.of(_dynamicForwards);
    _dynamicForwards.clear();
    final shell = _shell;
    _shell = null;
    final clients = List<SSHClient>.of(_clients);
    _clients.clear();
    activeForwards.clear();
    for (final s in subs) {
      try {
        await s.cancel();
      } catch (_) {}
    }
    for (final s in servers) {
      try {
        await s.close();
      } catch (_) {}
    }
    for (final f in remote) {
      try {
        f.close();
      } catch (_) {}
    }
    for (final f in dynamics) {
      try {
        await f.close();
      } catch (_) {}
    }
    if (shell != null) {
      try {
        shell.close();
      } catch (_) {}
    }
    for (final c in clients.reversed) {
      await _closeClient(c);
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _teardown();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

/// One SFTP tab. The widget owns the connection; this object survives tab
/// switches (and screen closes) so the browser reopens where you left it.
class SftpSession extends SessionTab {
  SftpSession(super.profile);

  /// Last directory visited, restored when the tab is reopened.
  String? path;
  bool transferring = false;
  bool Function()? handleBack;
  bool _closed = false;

  @override
  String get title => 'SFTP · ${profile.displayName}';

  void updateState(SessionState s) {
    if (_closed) return;
    state = s;
    notifyListeners();
  }

  void rememberPath(String p) => path = p;

  void setTransferring(bool value) {
    if (_closed || value == transferring) return;
    transferring = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    handleBack = null;
    super.dispose();
  }
}

/// Holds all open tabs (terminals and SFTP), like Tabby's tab bar.
class SessionManager extends ChangeNotifier {
  SessionManager(this.store, this.settings, {LinuxEnvService? linuxEnv})
      : linuxEnv = linuxEnv ?? LinuxEnvService();

  final Store store;
  final AppSettings settings;
  final LinuxEnvService linuxEnv;
  final List<SessionTab> sessions = [];
  int activeIndex = 0;
  bool _workspaceVisible = false;

  bool get workspaceVisible => _workspaceVisible && sessions.isNotEmpty;

  void showHosts() {
    if (!_workspaceVisible) return;
    _workspaceVisible = false;
    notifyListeners();
  }

  SessionTab? get active => sessions.isEmpty
      ? null
      : sessions[activeIndex.clamp(0, sessions.length - 1)];

  InteractiveTerminalSession? get activeTerminal {
    final a = active;
    return a is InteractiveTerminalSession ? a : null;
  }

  /// Reuse the last active shell only when the saved connection is unchanged.
  /// "New terminal" and Duplicate always open an independent PTY.
  TerminalSession? terminalFor(SshProfile profile) {
    bool matches(TerminalSession tab) =>
        tab.profile.id == profile.id &&
        _sameConnection(tab.profile, profile) &&
        (tab.state == SessionState.connected || tab.state == SessionState.connecting);
    final current = active;
    if (current is TerminalSession && matches(current)) return current;
    return sessions.reversed.whereType<TerminalSession>().where(matches).firstOrNull;
  }

  void resumeOrOpen(SshProfile profile) {
    final existing = terminalFor(profile);
    if (existing != null) {
      activate(sessions.indexOf(existing));
    } else {
      open(profile);
    }
  }

  void _add(SessionTab tab) {
    tab.addListener(notifyListeners);
    sessions.add(tab);
    activate(sessions.length - 1);
  }

  TerminalSession open(SshProfile profile) {
    final s = TerminalSession(
      profile: profile,
      store: store,
      settings: settings,
    );
    _add(s);
    s.connect();
    return s;
  }

  /// Opens an embedded local shell (Termux-style Android `/system/bin/sh`).
  LocalTerminalSession openLocalShell() {
    final existing = sessions
        .whereType<LocalTerminalSession>()
        .where((s) => s.kind == LocalShellKind.androidShell)
        .firstOrNull;
    if (existing != null) {
      activate(sessions.indexOf(existing));
      return existing;
    }
    final s = LocalTerminalSession(
      settings: settings,
      kind: LocalShellKind.androidShell,
      linuxEnv: linuxEnv,
    );
    _add(s);
    s.connect();
    return s;
  }

  /// Opens Ubuntu via embedded proot (equivalent to `proot-distro login ubuntu`).
  /// Caller must ensure [linuxEnv] is ready.
  LocalTerminalSession openLinuxEnv() {
    final existing = sessions
        .whereType<LocalTerminalSession>()
        .where((s) => s.kind == LocalShellKind.linuxEnv)
        .firstOrNull;
    if (existing != null) {
      activate(sessions.indexOf(existing));
      return existing;
    }
    final s = LocalTerminalSession(
      settings: settings,
      kind: LocalShellKind.linuxEnv,
      linuxEnv: linuxEnv,
    );
    _add(s);
    s.connect();
    return s;
  }

  /// Whether two profile objects describe the same SSH endpoint.
  static bool _sameConnection(SshProfile a, SshProfile b) =>
      a.sameEndpoint(b) &&
      a.auth == b.auth &&
      a.keyId == b.keyId &&
      a.jumpHostId == b.jumpHostId &&
      a.readyTimeout == b.readyTimeout;

  /// Opens an SFTP tab, or brings back the existing one for this host.
  SftpSession openSftp(SshProfile profile) {
    final tabs = sessions
        .whereType<SftpSession>()
        .where((s) => s.profile.id == profile.id);
    final matching =
        tabs.where((s) => _sameConnection(s.profile, profile)).firstOrNull;
    if (matching != null) {
      activate(sessions.indexOf(matching));
      return matching;
    }
    final existing = tabs.where((s) => !s.transferring).firstOrNull;
    if (existing != null) {
      // The host was edited since this tab was opened. The SFTP screen owns a
      // live connection built from the old profile, so drop the stale tab and
      // reopen it rather than mutating a live session's profile.
      final i = sessions.indexOf(existing);
      final rememberedPath = existing.profile.sameEndpoint(profile) ? existing.path : null;
      sessions.removeAt(i);
      existing.removeListener(notifyListeners);
      existing.dispose();
      if (i < activeIndex) activeIndex--;
      final reopened = SftpSession(profile)..path = rememberedPath;
      _add(reopened);
      return reopened;
    }
    final s = SftpSession(profile);
    _add(s);
    return s;
  }

  InteractiveTerminalSession duplicate(InteractiveTerminalSession s) {
    if (s is LocalTerminalSession) {
      return s.kind == LocalShellKind.linuxEnv
          ? openLinuxEnv()
          : openLocalShell();
    }
    return open(s.profile);
  }

  void activate(int i) {
    if (i < 0 || i >= sessions.length) return;
    _workspaceVisible = true;
    activeIndex = i;
    notifyListeners();
  }

  void reorder(int from, int to) {
    if (from < 0 || from >= sessions.length || to < 0 || to >= sessions.length) return;
    final active = this.active;
    final s = sessions.removeAt(from);
    sessions.insert(to, s);
    activeIndex = active == null ? 0 : sessions.indexOf(active);
    notifyListeners();
  }

  Future<void> closeSession(SessionTab s) async {
    final i = sessions.indexOf(s);
    if (i < 0) return;
    final wasActive = i == activeIndex;
    final current = active;
    sessions.removeAt(i);
    if (sessions.isEmpty) {
      activeIndex = 0;
      _workspaceVisible = false;
    } else if (wasActive) {
      // Closing the active tab: select the tab that took its place (or the
      // previous one when it was the last).
      activeIndex = i.clamp(0, sessions.length - 1);
    } else {
      // Closing another tab must not silently switch the active one.
      activeIndex = sessions.indexOf(current!);
    }
    s.removeListener(notifyListeners);
    notifyListeners();
    s.dispose();
  }

  /// Closes every tab (used by the notification's "Disconnect all" action).
  Future<void> closeAll() async {
    for (final s in List.of(sessions)) {
      await closeSession(s);
    }
  }

  int get connectedCount =>
      sessions.where((s) => s.state == SessionState.connected).length;

  int get liveCount => sessions.where((s) =>
      s.state == SessionState.connected || s.state == SessionState.connecting).length;

  @override
  void dispose() {
    for (final s in sessions) {
      s.removeListener(notifyListeners);
      s.dispose();
    }
    sessions.clear();
    super.dispose();
  }
}
