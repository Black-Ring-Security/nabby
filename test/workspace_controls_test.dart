import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:nabby/ui/new_tab_sheet.dart';
import 'package:nabby/ui/scheme_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app.dart';
import 'support/terminal.dart';

void main() {
  testWidgets(
    'new tab sorts favorites, filters groups, and returns the SFTP host',
    (tester) async {
      final store = await pumpNabby(tester, size: const Size(360, 680));
      final local = SshProfile(host: 'local', user: 'demo');
      final manager = tester
          .element(find.byType(HomeScreen))
          .read<SessionManager>();
      manager.sessions.add(FakeTerminalSession(local, 'Android shell'));
      final favorite = SshProfile(
        name: 'Starred',
        host: 'web.one',
        isFavorite: true,
      );
      final recent = SshProfile(
        name: 'Last server',
        host: 'web.two',
        lastUsed: DateTime(2025),
      );
      final grouped = SshProfile(
        name: 'Alpha',
        host: 'web.three',
        group: 'Work',
      );
      for (final p in [grouped, recent, favorite]) {
        await store.saveProfile(p);
      }
      await tester.pumpAndSettle();
      final picked = chooseNewTab(tester.element(find.byType(HomeScreen)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Duplicate'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Starred').last).dy,
        lessThan(tester.getTopLeft(find.text('Last server').last).dy),
      );
      final search = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await tester.tap(search);
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pumpAndSettle();
      await tester.enterText(search, 'work');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Alpha'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byTooltip('Open SFTP'),
        ),
      );
      await tester.pumpAndSettle();
      expect(await picked, (action: TabAction.files, profile: grouped));
    },
  );

  testWidgets('an ambiguous entry never picks the first host', (tester) async {
    final store = await pumpNabby(tester);
    for (final user in ['sam', 'lee']) {
      await store.saveProfile(SshProfile(user: user, host: 'shared.test'));
    }
    await tester.pumpAndSettle();
    final picked = chooseNewTab(tester.element(find.byType(HomeScreen)));
    await tester.pumpAndSettle();
    final search = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'shared.test');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(search, findsOneWidget);
    await tester.enterText(search, 'lee@shared.test');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final choice = await picked;
    expect(choice?.action, TabAction.terminal);
    expect(choice?.profile?.user, 'lee');
  });

  testWidgets(
    'new addresses prefill a draft without changing saved hosts in RTL',
    (tester) async {
      final store = await pumpNabby(
        tester,
        language: 'ar',
        size: const Size(640, 320),
      );
      final picked = chooseNewTab(tester.element(find.byType(HomeScreen)));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 198);
      await tester.pumpAndSettle();
      final search = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'dev@box.test:2200');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final choice = await picked;
      expect(choice?.action, TabAction.edit);
      expect(choice?.profile?.address, 'dev@box.test:2200');
      expect(store.profiles, isEmpty);
    },
  );

  testWidgets(
    'terminal size preview responds live and only persists on release',
    (tester) async {
      await pumpNabby(tester, size: const Size(390, 890));
      final settings = tester
          .element(find.byType(HomeScreen))
          .read<AppSettings>();
      await settings.applyBackup({'scrollback': 2048});
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(find.byType(Slider));
      final old = settings.fontSize;
      slider.onChanged!(24);
      await tester.pump();
      expect(
        tester.widget<SchemePreview>(find.byType(SchemePreview)).fontSize,
        24,
      );
      expect(settings.fontSize, old);
      slider.onChangeEnd!(24);
      await tester.pumpAndSettle();
      expect(settings.fontSize, 24);
      expect(AppSettings(await SharedPreferences.getInstance()).fontSize, 24);
      await tester.scrollUntilVisible(
        find.text('2,048'),
        320,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('2,048'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5,000'));
      await tester.pumpAndSettle();
      expect(settings.scrollback, 5000);
      expect(navigatorKey.currentState!.canPop(), isTrue);
    },
  );
}
