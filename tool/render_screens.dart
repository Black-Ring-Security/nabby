// Run with flutter test tool/render_screens.dart. Set NABBY_ARABIC_FONT_DIR to
// a folder containing NotoSansArabic-Regular.ttf and NotoSansArabic-Bold.ttf.
// Add --dart-define=NABBY_STORE_SCREENSHOTS=true for 1080x2160 store shots.
// Uses real Flutter layouts, test data only and no device or network access.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/main.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/color_schemes.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/sftp_transfer.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:nabby/ui/transfer_tile.dart';
import 'package:provider/provider.dart';

import '../test/support/app.dart';
import '../test/support/files.dart';

const _storeShots = bool.fromEnvironment('NABBY_STORE_SCREENSHOTS');
const _phone = _storeShots ? Size(405, 810) : Size(390, 844);
const _output = _storeShots ? 'build/previews/store' : 'build/previews';

Future<void> loadFonts() async {
  final sdk = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$sdk/bin/cache/artifacts/material_fonts';
  final arabic = Platform.environment['NABBY_ARABIC_FONT_DIR'];
  for (final family in {
    'Roboto': [
      for (final weight in ['Regular', 'Medium', 'Bold'])
        '$fonts/Roboto-$weight.ttf',
    ],
    if (arabic != null)
      'Noto Sans Arabic': [
        for (final weight in ['Regular', 'Bold'])
          '$arabic/NotoSansArabic-$weight.ttf',
      ],
    'MaterialIcons': ['$fonts/MaterialIcons-Regular.otf'],
    'SourceCodePro': ['assets/fonts/SourceCodePro.ttf'],
  }.entries) {
    final loader = FontLoader(family.key);
    for (final path in family.value) {
      loader.addFont(
        File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }
}

Future<void> save(WidgetTester tester, String screen) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find
        .ancestor(
          of: find.byType(NabbyApp),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  await tester.runAsync(() async {
    final ratio = _storeShots ? 1080 / _phone.width : 2.0;
    final image = await boundary.toImage(
      pixelRatio: boundary.size.width < 600 ? ratio : 1,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$_output/$screen.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Directory(_output).create(recursive: true);
    await loadFonts();
    await ColorSchemes.load();
  });

  for (final (mode, language) in [
    (ThemeMode.dark, 'en'),
    (ThemeMode.light, 'en'),
    (ThemeMode.dark, 'ar'),
  ]) {
    final ar = language == 'ar';
    final variant = ar ? 'ar' : mode.name;
    testWidgets('home and workspace in $variant', (tester) async {
      final store = await pumpNabby(
        tester,
        mode: mode,
        language: language,
        size: _phone,
      );
      final l10n = dialogStrings!;
      final sessions = tester
          .element(find.byType(HomeScreen))
          .read<SessionManager>();
      await save(tester, 'welcome-$variant');
      final web = SshProfile(
        name: ar ? 'خادم الويب' : 'Web server',
        group: ar ? 'الإنتاج' : 'Production',
        host: 'web.example.net',
        user: 'admin',
        isFavorite: true,
        color: 0xFF4E9AF1,
      );
      await store.saveProfile(web);
      await store.saveProfile(
        SshProfile(
          name: ar ? 'قاعدة البيانات' : 'Database',
          group: ar ? 'الإنتاج' : 'Production',
          host: 'db.example.net',
          user: 'dev',
          color: 0xFF26A69A,
        ),
      );
      await store.saveProfile(
        SshProfile(
          name: 'Raspberry Pi',
          group: ar ? 'المنزل' : 'Home',
          host: 'pi.local',
          user: 'pi',
          color: 0xFFAB77EC,
        ),
      );
      await store.saveProfile(
        SshProfile(
          name: ar ? 'النسخ الاحتياطي' : 'Backup',
          group: ar ? 'المنزل' : 'Home',
          host: '10.0.0.12',
          user: 'nas',
          port: 2200,
          isFavorite: true,
          color: 0xFFF79D65,
        ),
      );
      await tester.pumpAndSettle();
      await save(tester, 'hosts-$variant');
      final tab = TerminalSession(
        profile: web,
        store: store,
        settings: sessions.settings,
      )..state = SessionState.connected;
      sessions.sessions.add(tab);
      sessions.activate(0);
      await tester.pump();
      await tester.pump();
      const prompt = '\x1b[1;32madmin@web\x1b[0m:\x1b[1;34m~\x1b[0m\$ ';
      tab.terminal.write(
        '${prompt}uptime\r\n'
        ' 11:08:22 up 23 days, 6:02, 1 user\r\n'
        '\r\n${prompt}ls\r\n'
        '\x1b[1;34mbackup   logs   projects   www\x1b[0m\r\n'
        '\r\n${prompt}df -h /\r\n'
        'Filesystem  Size  Used Avail Use%\r\n'
        '/dev/vda1    80G   18G   62G  23%\r\n'
        '\r\n${prompt}tail logs/app.log\r\n'
        '11:07:51  Starting web service\r\n'
        '11:07:51  Loading configuration\r\n'
        '11:07:52  Database ready\r\n'
        '11:07:52  Cache ready\r\n'
        '11:07:53  Listening on port 8080\r\n'
        '11:08:00  \x1b[32m200\x1b[0m GET /health\r\n'
        '11:08:10  \x1b[32m200\x1b[0m GET /health\r\n'
        '11:08:20  \x1b[32m200\x1b[0m GET /health\r\n'
        '\r\n$prompt',
      );
      await save(tester, 'terminal-$variant');
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ready');
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('1/2'), findsOneWidget);
      await save(tester, 'find-$variant');
      await tester.tap(find.byTooltip(l10n.closeSearch));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(l10n.newTab));
      await tester.pumpAndSettle();
      await save(tester, 'new-tab-$variant');
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      sessions.showHosts();
      await save(tester, 'resume-$variant');
      tester.view.physicalSize = const Size(1024, 768);
      await save(tester, 'tablet-$variant');
      tester.view.physicalSize = _phone;
      await tester.pump();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await save(tester, 'settings-$variant');
      final transfer = Transfer('archive.tar.gz', false, 11340000)
        ..update(6742016);
      navigatorKey.currentState!.push(
        MaterialPageRoute(
          builder: (_) => SampleDirectory(
            session: sampleFilesSession(),
            transfers: TransferTile(transfer: transfer, onDismiss: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await save(tester, 'files-$variant');
    });
  }

  for (final locale in ['ar', 'en']) {
    testWidgets('editor $locale', (tester) async {
      await pumpNabby(tester, language: locale, size: _phone);
      await tester.tap(find.text(locale == 'ar' ? 'خادم جديد' : 'New host'));
      await tester.pumpAndSettle();
      await save(tester, 'host-$locale');
    });
  }
}
