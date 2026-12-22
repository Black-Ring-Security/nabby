import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/l10n/app_localizations.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/color_schemes.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:nabby/ui/terminal_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  @override
  Future<void> connect() async {}

  @override
  Future<void> close() async {}
}

class FakeTab extends SessionTab {
  FakeTab(super.profile, this.title);

  @override
  final String title;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tapping a tab switches the IndexedStack content and back',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await ColorSchemes.load();
    final store = Store(prefs);
    final settings = AppSettings(prefs)..keepScreenOn = false;
    final manager = SessionManager(store, settings);
    final profile = SshProfile(host: 'example.com', user: 'me');
    final first = FakeTerminalSession(profile, 'first');
    final second = FakeTerminalSession(profile, 'second');
    manager.sessions.addAll([first, second]);
    manager.activeIndex = 0;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<Store>.value(value: store),
          ChangeNotifierProvider<AppSettings>.value(value: settings),
          ChangeNotifierProvider<SessionManager>.value(value: manager),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const TerminalScreen(),
        ),
      ),
    );
    await tester.pump();

    IndexedStack stack() =>
        tester.widget<IndexedStack>(find.byType(IndexedStack));

    expect(stack().index, 0);
    expect(stack().children.length, manager.sessions.length);

    await tester.tap(find.text('second'));
    await tester.pump();
    expect(manager.activeIndex, 1);
    expect(stack().index, 1);

    await tester.tap(find.text('first'));
    await tester.pump();
    expect(manager.activeIndex, 0);
    expect(stack().index, 0);
    // Newly opened tabs can be far outside the list's layout cache.
    for (var i = 0; i < 12; i++) {
      manager.sessions.add(FakeTab(profile, 'tab $i'));
    }
    manager.activate(manager.sessions.length - 1);
    await tester.pump();
    await tester.pump();
    expect(find.text('tab 11').hitTestable(), findsOneWidget);
    manager.activate(0);
    await tester.pump();
    await tester.pump();
    expect(find.text('first').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('closing a tab before the active one keeps the active tab', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final manager = SessionManager(Store(prefs), AppSettings(prefs));
    final profile = SshProfile(host: 'example.com', user: 'me');
    final a = FakeTab(profile, 'a');
    final b = FakeTab(profile, 'b');
    final c = FakeTab(profile, 'c');
    manager.sessions.addAll([a, b, c]);
    manager.activate(1);

    await manager.closeSession(a);

    expect(manager.sessions, [b, c]);
    expect(manager.active, same(b));
  });

  test('closing the active tab selects its neighbour', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final manager = SessionManager(Store(prefs), AppSettings(prefs));
    final profile = SshProfile(host: 'example.com', user: 'me');
    final a = FakeTab(profile, 'a');
    final b = FakeTab(profile, 'b');
    final c = FakeTab(profile, 'c');
    manager.sessions.addAll([a, b, c]);
    manager.activate(1);

    await manager.closeSession(b);

    expect(manager.sessions, [a, c]);
    expect(manager.active, same(c));
  });

  test('closing the only tab leaves no active tab', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final manager = SessionManager(Store(prefs), AppSettings(prefs));
    final only = FakeTab(SshProfile(host: 'example.com', user: 'me'), 'only');
    manager.sessions.add(only);

    await manager.closeSession(only);

    expect(manager.sessions, isEmpty);
    expect(manager.active, isNull);
  });

  test('reordering tabs keeps the active tab', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final manager = SessionManager(Store(prefs), AppSettings(prefs));
    final profile = SshProfile(host: 'example.com', user: 'me');
    final a = FakeTab(profile, 'a');
    final b = FakeTab(profile, 'b');
    final c = FakeTab(profile, 'c');
    manager.sessions.addAll([a, b, c]);
    manager.activate(1);

    manager.reorder(0, 2);

    expect(manager.sessions, [b, c, a]);
    expect(manager.active, same(b));
  });
}
