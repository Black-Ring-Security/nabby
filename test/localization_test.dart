import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/l10n/app_localizations.dart';

void main() {
  test('loads English and Arabic', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect(en.localeName, 'en');
    expect(en.appName, 'Nabby');
    expect(en.closeTab, 'Close tab');

    final ar = await AppLocalizations.delegate.load(const Locale('ar'));
    expect(ar.localeName, 'ar');
    expect(ar.appName, isNotEmpty);
    expect(ar.closeTab, isNotEmpty);
    expect(ar.closeTab, isNot(en.closeTab));
    expect(ar.unlock, isNot(en.unlock));
  });

  test('declares English and Arabic as supported', () {
    expect(AppLocalizations.supportedLocales, contains(const Locale('en')));
    expect(AppLocalizations.supportedLocales, contains(const Locale('ar')));
    expect(AppLocalizations.delegate.isSupported(const Locale('ar')), isTrue);
    expect(AppLocalizations.delegate.isSupported(const Locale('en')), isTrue);
    expect(AppLocalizations.delegate.isSupported(const Locale('fr')), isFalse);
  });

  test('rejects unsupported locales', () {
    expect(
      () => AppLocalizations.delegate.load(const Locale('fr')),
      throwsA(isA<FlutterError>()),
    );
  });

  testWidgets('Arabic resolves through supportedLocales', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            l10n = AppLocalizations.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(l10n.localeName, 'ar');
    expect(l10n.closeTab, isNotEmpty);
  });
}
