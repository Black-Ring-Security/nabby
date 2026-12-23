import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:xterm/xterm.dart';

import '../models/profile.dart';

enum SessionState { connecting, connected, disconnected, failed }

/// Anything that lives in the workspace tab strip: a terminal or an SFTP tab.
abstract class SessionTab extends ChangeNotifier {
  SessionTab(this.profile);

  final SshProfile profile;
  String get title;
  SessionState state = SessionState.connecting;
}

/// Shared surface for SSH and local/Linux terminals in the workspace UI.
abstract class InteractiveTerminalSession extends SessionTab {
  InteractiveTerminalSession(super.profile);

  Terminal get terminal;
  TerminalController get controller;
  TerminalHighlight? _findHighlight;
  BufferRange? get findRange => _findHighlight?.range;

  void highlightFind(BufferRange? range) {
    final previous = _findHighlight;
    _findHighlight = null;
    previous?.p1.dispose();
    previous?.p2.dispose();
    previous?.dispose();
    if (range == null) return;
    final buffer = terminal.buffer;
    _findHighlight = controller.highlight(
      p1: buffer.createAnchorFromOffset(range.begin),
      p2: buffer.createAnchorFromOffset(range.end),
      color: const Color(0x99FFB520),
    );
  }

  String? remoteTitle;
  String? error;
  List<String> get activeForwards;

  bool ctrlLatched = false;
  bool altLatched = false;
  bool shiftLatched = false;

  /// True for phone-local shells (Android sh / Ubuntu). No SFTP or forwards.
  bool get isLocal => false;
  bool get supportsSftp => !isLocal;
  bool get supportsForwards => !isLocal;

  void toggleCtrl() {
    ctrlLatched = !ctrlLatched;
    notifyListeners();
  }

  void toggleAlt() {
    altLatched = !altLatched;
    notifyListeners();
  }

  void toggleShift() {
    shiftLatched = !shiftLatched;
    notifyListeners();
  }

  /// Sends a special key from the extra-keys bar, honouring latched modifiers.
  void sendKey(TerminalKey key) {
    final ctrl = ctrlLatched, alt = altLatched, shift = shiftLatched;
    clearLatches();
    terminal.keyInput(key, ctrl: ctrl, alt: alt, shift: shift);
  }

  void clearLatches() {
    if (!ctrlLatched && !altLatched && !shiftLatched) return;
    ctrlLatched = false;
    altLatched = false;
    shiftLatched = false;
    notifyListeners();
  }

  String applyLatches(String data) {
    if (!ctrlLatched && !altLatched && !shiftLatched) return data;
    if (data.isEmpty) return data;
    if (data.startsWith('\x1b')) {
      // An escape sequence (arrow key, ESC itself) is not a character to
      // modify: drop the latches instead of carrying them to the next key.
      clearLatches();
      return data;
    }
    var out = data;
    if (ctrlLatched && data.length == 1) {
      final c = data.toLowerCase().codeUnitAt(0);
      if (c >= 0x61 && c <= 0x7a) {
        out = String.fromCharCode(c - 0x60);
      } else if (c >= 0x5b && c <= 0x5f) {
        out = String.fromCharCode(c - 0x40);
      } else if (c == 0x20 || c == 0x40) {
        out = '\x00';
      } else if (c == 0x3f) {
        out = '\x7f';
      }
    }
    if (shiftLatched && out.length == 1) {
      final c = out.codeUnitAt(0);
      if (c >= 0x61 && c <= 0x7a) {
        out = String.fromCharCode(c - 0x20);
      }
    }
    if (altLatched) out = '\x1b$out';
    clearLatches();
    return out;
  }

  void wireTerminal({required bool vibrateOnBell}) {
    terminal.onTitleChange = (t) {
      remoteTitle = t;
      notifyListeners();
    };
    terminal.onBell = () {
      if (vibrateOnBell) HapticFeedback.mediumImpact();
    };
  }

  Future<void> connect();
  Future<void> close();
  Future<void> addForward(PortForward f) async {}

  @override
  void dispose() {
    terminal.onTitleChange = null;
    terminal.onBell = null;
    highlightFind(null);
    controller.dispose();
    super.dispose();
  }
}
