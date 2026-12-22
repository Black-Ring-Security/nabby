import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/main.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/app_lock.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Store> pumpNabby(
  WidgetTester tester, {
  String language = 'en',
  ThemeMode mode = ThemeMode.dark,
  Size size = const Size(390, 844),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  PackageInfo.setMockInitialValues(
    appName: 'Nabby',
    packageName: 'com.blackringsecurity.nabby',
    version: '1.1.1',
    buildNumber: '3',
    buildSignature: '',
  );
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = Store(prefs);
  final settings = AppSettings(prefs)
    ..locale = language
    ..themeMode = mode;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: store),
        ChangeNotifierProvider(create: (_) => SessionManager(store, settings)),
        ChangeNotifierProvider(create: (_) => AppLock(prefs)),
      ],
      child: const NabbyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('search includes collapsed groups without losing their state', (
    tester,
  ) async {
    final store = await pumpNabby(tester);
    await store.saveProfile(
      SshProfile(
        name: 'Orion',
        host: 'db.local',
        group: 'Work',
        isFavorite: true,
        lastUsed: DateTime(2025),
      ),
    );
    await store.saveProfile(
      SshProfile(name: 'Atlas', host: 'web.local', group: 'Work'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Orion'), findsOneWidget);
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.text('Orion'), findsNothing);
    await tester.enterText(find.byType(TextField), 'db.local');
    await tester.pumpAndSettle();
    expect(find.text('Orion'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Orion'), findsNothing);
    for (final tab in ['Favorites', 'Recent']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(find.text('Orion'), findsOneWidget);
      expect(find.text('Atlas'), findsNothing);
    }
  });
  testWidgets('new host validates offscreen fields and saves a valid host', (
    tester,
  ) async {
    final store = await pumpNabby(tester);
    await tester.tap(find.text('New host'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('TERM'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.profiles, isEmpty);
    expect(find.text('Required').hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), 'dev.example.com');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.profiles.single.host, 'dev.example.com');
    expect(find.text('root@dev.example.com'), findsWidgets);
  });

  testWidgets('Arabic home and search fit a short viewport with a keyboard', (
    tester,
  ) async {
    await pumpNabby(
      tester,
      size: const Size(320, 568),
      language: 'ar',
      mode: ThemeMode.light,
    );
    expect(
      Directionality.of(tester.element(find.byType(TextField))),
      TextDirection.rtl,
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.enterText(find.byType(TextField), 'me@dev:2222');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bolt).hitTestable(), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bolt), findsNothing);
  });
  testWidgets('quick search stays accessible while browsing a long list', (
    tester,
  ) async {
    final store = await pumpNabby(tester);
    for (var index = 0; index < 20; index++) {
      await store.saveProfile(
        SshProfile(name: 'Server $index', host: 'server-$index.lan'),
      );
    }
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'server-7');
    await tester.pumpAndSettle();
    expect(find.text('Server 7').hitTestable(), findsOneWidget);
    expect(find.text('Server 8'), findsNothing);
  });

  testWidgets('key actions and appearance settings work on a compact screen', (
    tester,
  ) async {
    await pumpNabby(tester, size: const Size(320, 568));
    await tester.tap(find.byIcon(Icons.key_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Generate new Ed25519 key'), findsOneWidget);
    expect(find.text('Paste private key'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Language'))).brightness,
      Brightness.light,
    );
  });

  testWidgets('recent hosts sort by use and omit untouched profiles', (
    tester,
  ) async {
    final store = await pumpNabby(tester, size: const Size(1024, 768));
    for (final name in ['Alpha', 'Beta', 'Gamma']) {
      await store.saveProfile(
        SshProfile(
          name: name,
          host: '${name.toLowerCase()}.example.com',
          lastUsed: switch (name) {
            'Alpha' => DateTime(2025, 1, 1),
            'Beta' => DateTime(2025, 2, 1),
            _ => null,
          },
        ),
      );
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recent'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Beta')).dy,
      lessThan(tester.getTopLeft(find.text('Alpha')).dy),
    );
    expect(find.text('Gamma'), findsNothing);
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    expect(find.text('Star a host to find it here.'), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Gamma'), findsOneWidget);
  });

  testWidgets('large text and a long group name remain usable after rotation', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await pumpNabby(tester, size: const Size(320, 640));
    const group = 'Customer environments / production / east';
    await store.saveProfile(
      SshProfile(name: 'Main', host: 'db.lan', group: group, isFavorite: true),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(group),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(group));
    await tester.pumpAndSettle();
    expect(find.text('Main'), findsNothing);
    tester.view.physicalSize = const Size(640, 320);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'db.lan');
    await tester.pumpAndSettle();
    expect(find.text('Main'), findsOneWidget);
  });
}
