// Run with flutter test tool/render_screens.dart. Set NABBY_ARABIC_FONT_DIR to
// a folder containing NotoSansArabic-Regular.ttf and NotoSansArabic-Bold.ttf.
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
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:provider/provider.dart';

import '../test/support/app.dart';
import '../test/support/files.dart';
import '../test/support/terminal.dart';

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
    final image = await boundary.toImage(pixelRatio: 1);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File(
      'build/previews/$screen.png',
    ).writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Directory('build/previews').create(recursive: true);
    await loadFonts();
    await ColorSchemes.load();
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('home and workspace in ${mode.name}', (tester) async {
      final store = await pumpNabby(tester, mode: mode);
      final sessions = tester
          .element(find.byType(HomeScreen))
          .read<SessionManager>();
      await save(tester, 'welcome-${mode.name}');
      final web = SshProfile(
        name: 'Web server',
        group: 'Production',
        host: 'web.example.net',
        user: 'admin',
        isFavorite: true,
        color: 0xFF4E9AF1,
      );
      await store.saveProfile(web);
      await store.saveProfile(
        SshProfile(
          name: 'Database',
          group: 'Production',
          host: 'db.example.net',
          user: 'dev',
          color: 0xFF26A69A,
        ),
      );
      await store.saveProfile(
        SshProfile(
          name: 'Raspberry Pi',
          group: 'Home',
          host: 'pi.local',
          user: 'pi',
          color: 0xFFAB77EC,
        ),
      );
      await store.saveProfile(
        SshProfile(
          name: 'Backup',
          group: 'Home',
          host: '10.0.0.12',
          user: 'nas',
          port: 2200,
          isFavorite: true,
          color: 0xFFF79D65,
        ),
      );
      await tester.pumpAndSettle();
      await save(tester, 'hosts-${mode.name}');
      final tab = FakeTerminalSession(web, web.displayName)
        ..state = SessionState.connected;
      sessions.sessions.add(tab);
      sessions.activate(0);
      await tester.pump();
      await tester.pump();
      tab.terminal.write(
        'admin@web:~\$ uptime\r\n 11:08:22 up 23 days,  6:02,  1 user\r\n'
        'admin@web:~\$ ls\r\n\x1b[34mbackup   projects   www\x1b[0m\r\nadmin@web:~\$ ',
      );
      await save(tester, 'terminal-${mode.name}');
      sessions.showHosts();
      await save(tester, 'resume-${mode.name}');
      tester.view.physicalSize = const Size(1024, 768);
      await save(tester, 'tablet-${mode.name}');
      tester.view.physicalSize = const Size(390, 844);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await save(tester, 'settings-${mode.name}');
      navigatorKey.currentState!.push(
        MaterialPageRoute(
          builder: (_) => SampleDirectory(session: sampleFilesSession()),
        ),
      );
      await tester.pumpAndSettle();
      await save(tester, 'files-${mode.name}');
    });
  }

  for (final locale in ['ar', 'en']) {
    testWidgets('editor $locale', (tester) async {
      await pumpNabby(tester, language: locale);
      await save(tester, 'welcome-$locale');
      await tester.tap(find.text(locale == 'ar' ? 'خادم جديد' : 'New host'));
      await tester.pumpAndSettle();
      await save(tester, 'host-$locale');
    });
  }
}
