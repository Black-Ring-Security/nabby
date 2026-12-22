import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/app_localizations.dart';
import 'services/app_lock.dart';
import 'services/color_schemes.dart';
import 'services/keepalive.dart';
import 'services/session.dart';
import 'services/settings.dart';
import 'services/store.dart';
import 'services/updates.dart';
import 'ui/dialogs.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['Source Code Pro'], await rootBundle.loadString('assets/licenses/OFL-SourceCodePro.txt'));
    yield LicenseEntryWithLineBreaks(
        ['Tabby', 'Tabby color schemes'], await rootBundle.loadString('assets/licenses/MIT-Tabby.txt'));
  });
  final prefs = await SharedPreferences.getInstance();
  await ColorSchemes.load();
  final settings = AppSettings(prefs);
  final store = Store(prefs);
  final sessions = SessionManager(store, settings);
  final appLock = AppLock(prefs);

  void syncKeepAlive() {
    final connected = sessions.connectedCount;
    BackgroundKeepAlive.update(
      sessions.sessions.isEmpty ? 0 : (connected < 1 ? 1 : connected),
      enabled: settings.backgroundService,
    );
  }

  sessions.addListener(syncKeepAlive);
  // Toggling "Stay connected in background" takes effect immediately.
  settings.addListener(syncKeepAlive);
  await BackgroundKeepAlive.init(onDisconnectAll: sessions.closeAll);
  syncKeepAlive();
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: store),
      ChangeNotifierProvider.value(value: sessions),
      ChangeNotifierProvider.value(value: appLock),
    ],
    child: const NabbyApp(),
  ));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    appLock.refreshSupport();
    Updates.check();
  });
}

class NabbyApp extends StatefulWidget {
  const NabbyApp({super.key});

  static ThemeData _theme(Brightness b, Color accent) {
    final dark = b == Brightness.dark;
    final background = dark ? const Color(0xFF0D121B) : const Color(0xFFF5F7FB);
    final panel = dark ? const Color(0xFF171F2C) : Colors.white;
    final border = dark ? const Color(0xFF2A3545) : const Color(0xFFDCE2EB);
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: b,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      surface: panel,
      outlineVariant: border,
    );
    final radius = BorderRadius.circular(14);
    final outline = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: border),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        border: outline,
        enabledBorder: outline,
        focusedBorder: outline.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        helperMaxLines: 3,
        errorMaxLines: 3,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 46),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panel,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
    );
  }

  @override
  State<NabbyApp> createState() => _NabbyAppState();
}

class _NabbyAppState extends State<NabbyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android 12+ refuses foreground-service starts in the background; retry
    // once the app is visible again.
    if (state == AppLifecycleState.resumed) BackgroundKeepAlive.retry();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppSettings>();
    final accent = Color(s.accentColor);
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      locale: s.locale == 'system' ? null : Locale(s.locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      themeMode: s.themeMode,
      theme: NabbyApp._theme(Brightness.light, accent),
      darkTheme: NabbyApp._theme(Brightness.dark, accent),
      builder: (context, child) => LockGate(child: child ?? const SizedBox.shrink()),
      home: const HomeScreen(),
    );
  }
}
