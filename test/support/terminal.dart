import 'package:nabby/services/session.dart';
import 'package:xterm/xterm.dart';

class FakeTerminalSession extends InteractiveTerminalSession {
  FakeTerminalSession(super.profile, this._title) {
    wireTerminal(vibrateOnBell: false);
  }

  final String _title;

  @override
  String get title => _title;

  @override
  final Terminal terminal = Terminal();

  @override
  late final TerminalController controller = TerminalController();

  @override
  final List<String> activeForwards = [];

  @override
  bool get isLocal => true;

  int attempts = 0;

  @override
  Future<void> connect() async {
    attempts++;
    state = SessionState.connected;
    notifyListeners();
  }

  @override
  Future<void> close() async {}
}

class FakeTab extends SessionTab {
  FakeTab(super.profile, this.title);

  @override
  final String title;
}
