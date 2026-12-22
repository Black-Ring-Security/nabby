import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/l10n/app_localizations.dart';
import 'package:nabby/services/app_lock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('plugins.flutter.io/local_auth');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('nabby/privacy'),
      null,
    );
  });

  void mockAuth({required bool result}) {
    messenger.setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'authenticate':
          return result;
        case 'isDeviceSupported':
          return true;
        case 'getAvailableBiometrics':
          return <String>['fingerprint'];
        default:
          return null;
      }
    });
  }

  Future<AppLock> makeLock([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    final prefs = await SharedPreferences.getInstance();
    return AppLock(prefs);
  }

  Widget gate(AppLock lock) => ChangeNotifierProvider.value(
    value: lock,
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const LockGate(child: Scaffold(body: Text('app content'))),
    ),
  );

  test('disabled by default', () async {
    final lock = await makeLock();
    addTearDown(lock.dispose);
    expect(lock.enabled, isFalse);
    expect(lock.locked, isFalse);
  });

  test('enabling persists appLock and locks the next cold start', () async {
    final lock = await makeLock();
    addTearDown(lock.dispose);
    await lock.setEnabled(true);
    expect(lock.enabled, isTrue);
    expect(lock.locked, isFalse);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('appLock'), isTrue);

    final coldStart = AppLock(prefs);
    addTearDown(coldStart.dispose);
    expect(coldStart.enabled, isTrue);
    expect(coldStart.locked, isTrue);

    await coldStart.setEnabled(false);
    expect(prefs.getBool('appLock'), isFalse);
  });

  test('stays unlocked on cold start when the setting is off', () async {
    final lock = await makeLock({'appLock': false});
    addTearDown(lock.dispose);
    expect(lock.enabled, isFalse);
    expect(lock.locked, isFalse);
  });

  test('unlock clears the lock after successful auth', () async {
    mockAuth(result: true);
    final lock = await makeLock({'appLock': true});
    addTearDown(lock.dispose);
    expect(lock.locked, isTrue);

    expect(await lock.unlock(), isTrue);
    expect(lock.locked, isFalse);
  });

  test('failed auth keeps the lock', () async {
    mockAuth(result: false);
    final lock = await makeLock({'appLock': true});
    addTearDown(lock.dispose);

    expect(await lock.unlock(), isFalse);
    expect(lock.locked, isTrue);
  });

  test(
    'leaving immediately after unlock relocks on the first hidden frame',
    () async {
      mockAuth(result: true);
      final lock = await makeLock({'appLock': true});
      addTearDown(lock.dispose);
      expect(await lock.unlock(), isTrue);
      lock.didChangeAppLifecycleState(AppLifecycleState.hidden);
      expect(lock.locked, isTrue);
      expect(await lock.unlock(), isTrue);
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(lock.locked, isTrue);
    },
  );

  test('Android screen protection follows saved lock preference', () async {
    final states = <bool>[];
    messenger.setMockMethodCallHandler(const MethodChannel('nabby/privacy'), (
      call,
    ) async {
      expect(call.method, 'protectScreen');
      states.add(call.arguments as bool);
      return null;
    });
    final lock = await makeLock({'appLock': true});
    addTearDown(lock.dispose);
    await lock.syncScreenProtection();
    await lock.setEnabled(false);
    await lock.setEnabled(true);
    expect(states, [true, false, true]);
  });

  test('refreshSupport reads the platform capabilities', () async {
    mockAuth(result: true);
    final lock = await makeLock();
    addTearDown(lock.dispose);

    await lock.refreshSupport();
    expect(lock.supported, isTrue);
  });

  test(
    'refreshSupport marks the lock unsupported when the plugin fails',
    () async {
      messenger.setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: 'unavailable');
      });
      final lock = await makeLock();
      addTearDown(lock.dispose);

      await lock.refreshSupport();
      expect(lock.supported, isFalse);
    },
  );

  testWidgets(
    'LockGate covers the app while locked and reveals it after unlock',
    (tester) async {
      // The automatic prompt fails, so the lock UI stays up.
      mockAuth(result: false);
      final lock = await makeLock({'appLock': true});

      await tester.pumpWidget(gate(lock));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.text('Unlock'), findsOneWidget);
      expect(find.text('app content'), findsOneWidget);
      AbsorbPointer guard() => tester.widget<AbsorbPointer>(
        find
            .ancestor(
              of: find.text('app content'),
              matching: find.byType(AbsorbPointer),
            )
            .first,
      );
      expect(guard().absorbing, isTrue);
      expect(find.bySemanticsLabel('app content'), findsNothing);

      mockAuth(result: true);
      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();

      expect(lock.locked, isFalse);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.text('app content'), findsOneWidget);
      expect(guard().absorbing, isFalse);
      expect(find.bySemanticsLabel('app content'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      lock.dispose();
    },
  );

  testWidgets('LockGate shows the child directly when the lock is disabled', (
    tester,
  ) async {
    final lock = await makeLock();

    await tester.pumpWidget(gate(lock));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.text('app content'), findsOneWidget);
    final guard = tester.widget<AbsorbPointer>(
      find
          .ancestor(
            of: find.text('app content'),
            matching: find.byType(AbsorbPointer),
          )
          .first,
    );
    expect(guard.absorbing, isFalse);

    await tester.pumpWidget(const SizedBox());
    lock.dispose();
  });
}
