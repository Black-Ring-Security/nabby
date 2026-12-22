import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/color_schemes.dart';
import 'package:nabby/services/keys.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:nabby/ui/scheme_picker.dart';

import 'support/app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'fingerprint is independent of comments and invalid lines do not crash',
    () {
      const line = 'ssh-ed25519 YWJj device';
      expect(
        KeyTools.fingerprint(line),
        KeyTools.fingerprint('ssh-ed25519 YWJj other'),
      );
      expect(KeyTools.fingerprint(line), startsWith('SHA256:'));
      expect(KeyTools.fingerprint(''), isNull);
      expect(KeyTools.fingerprint('ssh-ed25519 ???'), isNull);
    },
  );

  testWidgets('details and clipboard expose only the public key', (
    tester,
  ) async {
    final store = await pumpNabby(tester, size: const Size(360, 640));
    FlutterSecureStorage.setMockInitialValues({});
    final pair = KeyTools.generateEd25519('test');
    final key = StoredKey(
      name: 'Work',
      publicKey: pair.publicLine,
      type: 'ssh-ed25519',
    );
    await store.saveKey(key, pem: pair.pem);
    await store.saveProfile(
      SshProfile(name: 'Gateway', host: 'box.test', keyId: key.id),
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.key_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(find.text('Gateway'), findsOneWidget);
    expect(find.text(pair.publicLine), findsOneWidget);
    expect(find.textContaining('PRIVATE KEY'), findsNothing);
    await tester.ensureVisible(find.text('Copy public key'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy public key'));
    await tester.pumpAndSettle();
    expect(copied, pair.publicLine);
  });

  testWidgets('color scheme picker shows current, empty and reset states', (
    tester,
  ) async {
    await pumpNabby(tester, size: const Size(320, 568));
    final saved = ColorSchemes.all;
    addTearDown(() => ColorSchemes.all = saved);
    ColorScheme16 makeScheme(String name, Color background) => ColorScheme16(
      name: name,
      foreground: Colors.white,
      background: background,
      cursor: Colors.white,
      colors: ColorSchemes.fallback.colors,
    );
    ColorSchemes.all = [
      makeScheme('Snow', Colors.white),
      makeScheme('Night', Colors.black),
    ];
    final next = pickScheme(tester.element(find.byType(HomeScreen)), 'Night');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Night')).dy,
      lessThan(tester.getTopLeft(find.text('Snow')).dy),
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 245);
    await tester.enterText(find.byType(TextField), 'nonexistent');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(find.text('Night'), findsNothing);
    await tester.tap(find.text('Snow'));
    await tester.pumpAndSettle();
    expect(await next, 'Snow');
  });
}
