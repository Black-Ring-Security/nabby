// Linux-desktop platform behavior, driven by platformOverrideForTest.
// The rest of the suite simulates Android via test/support/app.dart;
// these tests pin the opposite view: what a desktop user actually sees.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/l10n/app_localizations.dart';
import 'package:nabby/main.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/app_lock.dart';
import 'package:nabby/services/keys.dart';
import 'package:nabby/services/local_shell.dart';
import 'package:nabby/services/platform_info.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/session_switcher.dart';
import 'package:nabby/ui/settings_screen.dart';
import 'package:nabby/ui/workspace.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app.dart';
import 'support/files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => platformOverrideForTest = TargetPlatform.linux);
  tearDown(() => platformOverrideForTest = null);

  Future<({Store store, AppSettings settings, SessionManager manager})>
  pumpDesktop(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    Map<String, Object> prefsValues = const {},
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    PackageInfo.setMockInitialValues(
      appName: 'Nabby',
      packageName: 'com.blackringsecurity.nabby',
      version: '1.1.7',
      buildNumber: '9',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues(prefsValues);
    // In-memory secure storage so Store.saveKey completes in widget tests
    // (the binary linux plugin is not registered in the test harness).
    final secure = <String, String>{};
    const secureChannel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          switch (call.method) {
            case 'read':
              return secure[args['key']];
            case 'write':
              secure[args['key']] = args['value'];
              return null;
            case 'delete':
              secure.remove(args['key']);
              return null;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(secureChannel, null),
    );
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    final settings = AppSettings(prefs)
      ..keepScreenOn = false
      ..locale = 'en'
      ..themeMode = ThemeMode.dark;
    final manager = SessionManager(store, settings);
    addTearDown(manager.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: store),
          ChangeNotifierProvider.value(value: manager),
          ChangeNotifierProvider(create: (_) => AppLock(prefs)),
        ],
        child: const RepaintBoundary(child: NabbyApp()),
      ),
    );
    await tester.pumpAndSettle();
    return (store: store, settings: settings, manager: manager);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  Future<void> scrollSettingsToEnd(WidgetTester tester) async {
    final list = find.byType(ListView).first;
    for (var i = 0; i < 8; i++) {
      await tester.drag(list, const Offset(0, -900));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpAndSettle();
  }

  group('extra-key defaults follow the platform, saved values win', () {
    test('fresh desktop install defaults extra keys off', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(AppSettings(prefs).showExtraKeys, isFalse);
    });

    test('saved true preference is preserved on desktop', () async {
      SharedPreferences.setMockInitialValues({
        'settings': '{"showExtraKeys":true}',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(AppSettings(prefs).showExtraKeys, isTrue);
    });

    test('fresh android install defaults extra keys on', () async {
      platformOverrideForTest = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(AppSettings(prefs).showExtraKeys, isTrue);
    });

    test('saved false preference is preserved on android', () async {
      platformOverrideForTest = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({
        'settings': '{"showExtraKeys":false}',
      });
      final prefs = await SharedPreferences.getInstance();
      expect(AppSettings(prefs).showExtraKeys, isFalse);
    });
  });

  for (final size in const [
    Size(800, 600),
    Size(1024, 768),
    Size(1280, 720),
    Size(1600, 900),
  ]) {
    testWidgets(
      'home at $size: local terminal yes, linux env no, no overflow',
      (tester) async {
        await pumpDesktop(tester, size: size);
        expect(tester.takeException(), isNull);
        expect(find.text('Local Terminal'), findsOneWidget);
        expect(find.text('Linux env'), findsNothing);
      },
    );
  }

  testWidgets('local terminal tile opens a local session on desktop', (
    tester,
  ) async {
    final pumped = await pumpDesktop(tester);
    await tester.tap(find.text('Local Terminal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final locals = pumped.manager.sessions.whereType<LocalTerminalSession>();
    expect(locals, hasLength(1));
    expect(locals.single.kind, LocalShellKind.androidShell);
  });

  testWidgets('settings hides android-only controls on desktop', (
    tester,
  ) async {
    await pumpDesktop(tester);
    await openSettings(tester);
    // Appearance section (visible immediately or after a short scroll).
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Extra keys bar'), findsOneWidget);
    expect(find.text('Linux env'), findsNothing);
    expect(find.text('Keep screen on in terminal'), findsNothing);
    expect(find.text('Vibrate on bell'), findsNothing);

    await scrollSettingsToEnd(tester);
    expect(find.text('Stay connected in background'), findsNothing);
    expect(find.text('Allow unrestricted background activity'), findsNothing);
    expect(find.text('Check for updates'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings width follows desktop window size', (tester) async {
    await pumpDesktop(tester, size: const Size(1280, 800));
    await openSettings(tester);
    BoxConstraints settingsConstraints() {
      final box = tester.widget<ConstrainedBox>(
        find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(ConstrainedBox),
            )
            .first,
      );
      return box.constraints;
    }

    expect(settingsConstraints().maxWidth, 1040);
    // Below the 760px wide threshold the settings column falls back to 720.
    tester.view.physicalSize = const Size(720, 600);
    await tester.pumpAndSettle();
    expect(settingsConstraints().maxWidth, 720);
  });

  testWidgets('keys screen hides share actions on desktop', (tester) async {
    final pumped = await pumpDesktop(tester);
    final generated = KeyTools.generateEd25519('phase6-probe');
    final key = StoredKey(
      name: 'Probe',
      publicKey: generated.publicLine,
      type: 'ssh-ed25519',
    );
    await pumped.store.saveKey(key, pem: generated.pem);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.key_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Probe'), findsOneWidget);

    // Details sheet: copy stays, share is gone.
    await tester.tap(find.text('Probe'));
    await tester.pumpAndSettle();
    expect(find.text('Copy public key'), findsOneWidget);
    expect(find.text('Share public key'), findsNothing);
    await tester.tapAt(const Offset(640, 30));
    await tester.pumpAndSettle();

    // Row popup menu: same expectation.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    expect(find.text('Copy public key'), findsOneWidget);
    expect(find.text('Share public key'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sftp browser renders at desktop sizes without overflow', (
    tester,
  ) async {
    await pumpDesktop(tester, size: const Size(1280, 800));
    navigatorKey.currentState!.push(
      MaterialPageRoute(
        builder: (_) => SampleDirectory(session: sampleFilesSession()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('deploy.sh'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 600);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('deploy.sh'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('desktop shell', () {
    final sidebar = find.byKey(const ValueKey('desktop-sidebar'));

    testWidgets('sidebar shows sections at wide size', (tester) async {
      await pumpDesktop(tester, size: const Size(1280, 800));
      expect(sidebar, findsOneWidget);
      expect(tester.getSize(sidebar).width, 248);
      expect(find.text('Hosts'), findsOneWidget);
      expect(find.text('SSH keys'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sidebar auto-collapses to rail at 800px width', (
      tester,
    ) async {
      await pumpDesktop(tester, size: const Size(800, 600));
      expect(tester.getSize(sidebar).width, 64);
      expect(find.text('Hosts'), findsNothing);
    });

    testWidgets('sidebar collapse toggle expands and collapses', (
      tester,
    ) async {
      await pumpDesktop(tester, size: const Size(1280, 800));
      await tester.tap(find.byTooltip('Collapse sidebar'));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebar).width, 64);
      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebar).width, 248);
    });

    testWidgets('sidebar settings navigates to settings screen', (
      tester,
    ) async {
      await pumpDesktop(tester, size: const Size(1280, 800));
      await tester.tap(find.byIcon(Icons.settings));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('open session appears in sidebar and can be closed', (
      tester,
    ) async {
      final pumped = await pumpDesktop(tester, size: const Size(1280, 800));
      await tester.tap(find.text('Local Terminal'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(pumped.manager.sessions, hasLength(1));
      // The session shows up as a row inside the sidebar.
      expect(
        find.descendant(of: sidebar, matching: find.byType(SessionIcon)),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: sidebar, matching: find.byTooltip('Close tab')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(pumped.manager.sessions, isEmpty);
      expect(
        find.descendant(of: sidebar, matching: find.byTooltip('Close tab')),
        findsNothing,
      );
      // Back on the hosts section with its local-terminal tile.
      expect(find.text('Local Terminal'), findsOneWidget);
    });

    testWidgets('Ctrl+Alt+T opens a local terminal', (tester) async {
      final pumped = await pumpDesktop(tester, size: const Size(1280, 800));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
      await tester.pump();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(pumped.manager.sessions, hasLength(1));
    });

    testWidgets('android keeps the mobile workspace, no sidebar', (
      tester,
    ) async {
      await pumpNabby(tester, size: const Size(1280, 800));
      expect(find.byType(Workspace), findsOneWidget);
      expect(sidebar, findsNothing);
    });
  });

  testWidgets('desktop locale delegates resolve (en sanity)', (tester) async {
    await pumpDesktop(tester);
    final context = tester.element(find.byType(Scaffold).first);
    expect(AppLocalizations.of(context).linuxEnv, 'Linux env');
  });
}
