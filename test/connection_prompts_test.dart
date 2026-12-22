import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/l10n/app_localizations.dart';
import 'package:nabby/services/ssh_connector.dart';
import 'package:nabby/ui/dialogs.dart';

import 'support/app.dart';

void main() {
  test('only a plain password prompt can reuse a remembered password', () {
    expect(isPasswordPrompt(' Password: '), isTrue);
    expect(isPasswordPrompt('PASSWORD'), isTrue);
    for (final challenge in [
      'One-time password:',
      'New password:',
      'Password + token:',
      'Please enter password or code',
      'OTP',
    ]) {
      expect(isPasswordPrompt(challenge), isFalse);
    }
  });

  testWidgets('a pasted SSH URL is previewed and saved as individual fields', (
    tester,
  ) async {
    final store = await pumpNabby(tester);
    await tester.tap(find.text('New host'));
    await tester.pumpAndSettle();
    final host = find.byType(TextFormField).at(1);
    await tester.enterText(host, 'ssh://dev@[2001:db8::1]:2200');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use dev@[2001:db8::1]:2200'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = store.profiles.single;
    expect(saved.host, '2001:db8::1');
    expect(saved.user, 'dev');
    expect(saved.port, 2200);
  });

  testWidgets(
    'back asks before discarding a host and cancellation keeps the draft',
    (tester) async {
      final store = await pumpNabby(tester);
      await tester.tap(find.text('New host'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(1), 'private.test');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('private.test'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(store.profiles, isEmpty);
      expect(find.byType(TextFormField), findsNothing);
    },
  );

  testWidgets(
    'compact Arabic password prompt keeps secret entry LTR and submits once',
    (tester) async {
      await pumpNabby(tester, language: 'ar', size: const Size(320, 568));
      final strings = AppLocalizations.of(navigatorKey.currentContext!);
      final response = promptSecret(
        title: strings.passwordForHost('dev@very-long-example-host.test:2200'),
        message: strings.authenticationRetry,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 264);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(input).textDirection,
        TextDirection.ltr,
      );
      expect(tester.widget<EditableText>(input).obscureText, isTrue);
      await tester.enterText(input, 'typed');
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.ok));
      await tester.pumpAndSettle();
      final result = await response;
      expect(result?.remember, isTrue);
      expect(result?.value, 'typed');
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'the text prompt selects the existing name and releases focus on submit',
    (tester) async {
      await pumpNabby(tester);
      final future = promptText('Rename', initial: 'old.txt');
      await tester.pumpAndSettle();
      final edit = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(edit).controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 7),
      );
      await tester.enterText(edit, 'new.txt');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(await future, 'new.txt');
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}
