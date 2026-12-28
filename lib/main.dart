import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/app_localizations.dart';
import 'services/app_lock.dart';
import 'services/color_schemes.dart';
import 'services/keepalive.dart';
import 'services/platform_info.dart';
import 'services/session.dart';
import 'services/settings.dart';
import 'services/store.dart';
import 'services/updates.dart';
import 'ui/desktop/desktop_shell.dart';
import 'ui/dialogs.dart';
import 'ui/workspace.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Source Code Pro',
    ], await rootBundle.loadString('assets/licenses/OFL-SourceCodePro.txt'));
    yield LicenseEntryWithLineBreaks([
      'Tabby',
      'Tabby color schemes',
    ], await rootBundle.loadString('assets/licenses/MIT-Tabby.txt'));
  });
  final prefs = await SharedPreferences.getInstance();
  await ColorSchemes.load();
  final settings = AppSettings(
    prefs,
    onSaveError: () {
      final strings = dialogStrings;
      if (strings != null) toast(strings.preferencesError);
    },
  );
  final store = Store(prefs);
  final sessions = SessionManager(store, settings);
  final appLock = AppLock(prefs);
  await appLock.syncScreenProtection();

  void syncKeepAlive() {
    BackgroundKeepAlive.update(
      sessions.liveCount,
      enabled: settings.backgroundService,
      language: settings.locale,
    );
  }

  // The foreground-service keepalive is Android-only; desktop sockets
  // stay open without it.
  if (!isDesktopPlatform) {
    sessions.addListener(syncKeepAlive);
    // Toggling "Stay connected in background" takes effect immediately.
    settings.addListener(syncKeepAlive);
    await BackgroundKeepAlive.init(onDisconnectAll: sessions.closeAll);
    syncKeepAlive();
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: store),
        ChangeNotifierProvider.value(value: sessions),
        ChangeNotifierProvider.value(value: appLock),
      ],
      child: const NabbyApp(),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    appLock.refreshSupport();
    Updates.check();
  });
}

class NabbyApp extends StatefulWidget {
  const NabbyApp({super.key});

  static ThemeData _theme(Brightness b, Color accent) {
    final dark = b == Brightness.dark;
    final background = dark ? const Color(0xFF0C1016) : const Color(0xFFF5F7FA);
    final panel = dark ? const Color(0xFF161C25) : Colors.white;
    final border = dark ? const Color(0xFF2B3441) : const Color(0xFFDCE2EA);
    final neutral = dark ? const Color(0xFF202936) : const Color(0xFFE9EEF5);
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: b,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      surface: panel,
      surfaceContainerLow: panel,
      surfaceContainer: neutral,
      surfaceContainerHigh: neutral,
      surfaceContainerHighest: dark
          ? const Color(0xFF2B3749)
          : const Color(0xFFDFE7F0),
      onSurface: dark ? const Color(0xFFF2F5FA) : const Color(0xFF151D29),
      onSurfaceVariant: dark
          ? const Color(0xFFA6B3C6)
          : const Color(0xFF505F73),
      outlineVariant: border,
      primary: accent.toARGB32() == 0xFF4E9AF1
          ? (dark ? const Color(0xFF80B8FF) : const Color(0xFF105EC7))
          : null,
      onPrimary: accent.toARGB32() == 0xFF4E9AF1
          ? (dark ? const Color(0xFF06192F) : Colors.white)
          : null,
    );
    final radius = BorderRadius.circular(12);
    const fallbacks = ['Noto Sans Arabic', 'sans-serif'];
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final outline = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(color: border),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      fontFamilyFallback: fallbacks,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontFamilyFallback: fallbacks,
          color: scheme.onSurface,
          fontSize: 21,
          fontWeight: FontWeight.w600,
          letterSpacing: -.4,
        ),
        actionsIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        isDense: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontFamilyFallback: fallbacks,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: border),
        backgroundColor: panel,
        selectedColor: Color.alphaBlend(
          scheme.primary.withValues(alpha: .16),
          panel,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panel,
        shape: shape.copyWith(side: BorderSide(color: border)),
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
      builder: (context, child) =>
          LockGate(child: child ?? const SizedBox.shrink()),
      home: isDesktopPlatform ? const DesktopShell() : const Workspace(),
    );
  }
}
