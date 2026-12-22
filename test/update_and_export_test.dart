import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/updates.dart';
import 'package:nabby/ui/backup_actions.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:provider/provider.dart';

import 'support/app.dart';
import 'support/terminal.dart';

void main() {
  const play = MethodChannel('de.ffuf.in_app_update/methods');
  late List<String> calls;
  late Map<String, Object> state;

  setUp(() {
    calls = [];
    state = {
      'updateAvailability': 2,
      'immediateAllowed': true,
      'flexibleAllowed': true,
      'availableVersionCode': 9,
      'installStatus': 0,
      'packageName': 'com.blackringsecurity.nabby',
      'updatePriority': 0,
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(play, (call) async {
          calls.add(call.method);
          if (call.method == 'checkForUpdate') return state;
          if (call.method == 'startFlexibleUpdate') state['installStatus'] = 11;
          return null;
        });
  });

  testWidgets('startup and completed downloads wait for an explicit review', (
    tester,
  ) async {
    await pumpNabby(tester);
    unawaited(Updates.check());
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Update available'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls, ['checkForUpdate', 'checkForUpdate', 'startFlexibleUpdate']);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect(find.text('Restart Nabby to install the update?'), findsOneWidget);
    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();
    expect(calls.last, 'completeFlexibleUpdate');
  });

  testWidgets('restart warns about open tabs and cancelling keeps them alive', (
    tester,
  ) async {
    await pumpNabby(tester);
    final manager = tester
        .element(find.byType(HomeScreen))
        .read<SessionManager>();
    manager.sessions.add(FakeTab(SshProfile(host: 'one.test'), 'one'));
    state['flexibleAllowed'] = false;
    final check = Updates.check(manual: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('stops file transfers'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await check;
    expect(calls, ['checkForUpdate']);
    expect(manager.sessions, hasLength(1));
  });

  testWidgets('manual update status follows the app language', (tester) async {
    await pumpNabby(tester, language: 'ar');
    state['updateAvailability'] = 1;
    unawaited(Updates.check(manual: true));
    await tester.pumpAndSettle();
    expect(find.text('لديك أحدث إصدار.'), findsOneWidget);
  });

  testWidgets(
    'backup explains what stays readable without offering absent keys',
    (tester) async {
      await pumpNabby(tester);
      final export = exportBackup(tester.element(find.byType(HomeScreen)));
      await tester.pumpAndSettle();
      expect(find.textContaining('startup commands'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await export;
    },
  );

  testWidgets(
    'backup passphrases validate and clear when keys are deselected',
    (tester) async {
      final store = await pumpNabby(tester, size: const Size(350, 620));
      store.keys.add(StoredKey(name: 'demo'));
      final export = exportBackup(tester.element(find.byType(HomeScreen)));
      await tester.pumpAndSettle();
      final choice = find.byType(CheckboxListTile);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(find.textContaining('only the keys'), findsOneWidget);
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      bool enabled() =>
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Export'))
              .onPressed !=
          null;
      expect(enabled(), isFalse);
      await tester.enterText(fields.first, 'short');
      await tester.pump();
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      await tester.enterText(fields.first, 'a longer phrase');
      await tester.enterText(fields.last, 'a different phrase');
      await tester.pump();
      expect(find.text('Passphrases don’t match.'), findsOneWidget);
      expect(enabled(), isFalse);
      await tester.enterText(fields.last, 'a longer phrase');
      await tester.pumpAndSettle();
      expect(enabled(), isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(fields, findsNothing);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(enabled(), isFalse);
      expect(find.text('a longer phrase'), findsNothing);
      await tester.tap(find.text(dialogStrings!.cancel));
      await tester.pumpAndSettle();
      await export;
    },
  );
}
