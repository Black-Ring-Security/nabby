import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/main.dart';
import 'package:nabby/services/app_lock.dart';
import 'package:nabby/services/platform_info.dart';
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
  // Tests simulate the Android app (mocked Android channels) even when the
  // host running flutter test is a Linux desktop.
  platformOverrideForTest = TargetPlatform.android;
  addTearDown(() => platformOverrideForTest = null);
  PackageInfo.setMockInitialValues(
    appName: 'Nabby',
    packageName: 'com.blackringsecurity.nabby',
    version: '1.1.6',
    buildNumber: '8',
    buildSignature: '',
  );
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = Store(prefs);
  final settings = AppSettings(prefs)
    ..keepScreenOn = false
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
      child: const RepaintBoundary(child: NabbyApp()),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}
