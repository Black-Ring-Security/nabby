import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppSettings> _settingsWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  return AppSettings(prefs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('locale roundtrips through toJson and _apply', () async {
    final settings = await _settingsWith({});
    expect(settings.locale, 'system');

    await settings.update((s) => s.locale = 'ar');
    final prefs = await SharedPreferences.getInstance();
    final saved =
        jsonDecode(prefs.getString('settings')!) as Map<String, dynamic>;
    expect(saved['locale'], 'ar');

    final reloaded = AppSettings(prefs);
    expect(reloaded.locale, 'ar');
    expect(reloaded.toJson()['locale'], 'ar');
  });

  test('locale roundtrips through applyBackup', () async {
    final settings = await _settingsWith({});
    await settings.applyBackup({'locale': 'en'});

    final prefs = await SharedPreferences.getInstance();
    expect(AppSettings(prefs).locale, 'en');
  });

  test('full toJson/_apply roundtrip keeps values', () async {
    final settings = await _settingsWith({});
    await settings.update((s) {
      s
        ..locale = 'ar'
        ..fontSize = 20.5
        ..scrollback = 5000
        ..themeMode = ThemeMode.light
        ..cursor = 'bar'
        ..keepScreenOn = false
        ..accentColor = 0xFF112233;
    });

    final copy = await _settingsWith({
      'settings': jsonEncode(settings.toJson()),
    });
    expect(copy.locale, 'ar');
    expect(copy.fontSize, 20.5);
    expect(copy.scrollback, 5000);
    expect(copy.themeMode, ThemeMode.light);
    expect(copy.cursor, 'bar');
    expect(copy.keepScreenOn, isFalse);
    expect(copy.accentColor, 0xFF112233);
  });

  test('clamps out-of-range font size and scrollback', () async {
    final big = await _settingsWith({
      'settings': jsonEncode({'fontSize': 1000, 'scrollback': 999999999}),
    });
    expect(big.fontSize, 32);
    expect(big.scrollback, 1000000);

    final small = await _settingsWith({
      'settings': jsonEncode({'fontSize': -3, 'scrollback': 1}),
    });
    expect(small.fontSize, 6);
    expect(small.scrollback, 100);
  });

  test('parses numeric strings and drops non-finite values', () async {
    final parsed = await _settingsWith({
      'settings': jsonEncode({'fontSize': '15.5', 'scrollback': '2048'}),
    });
    expect(parsed.fontSize, 15.5);
    expect(parsed.scrollback, 2048);

    final bad = await _settingsWith({
      'settings': jsonEncode({'fontSize': 'NaN', 'scrollback': 'huge'}),
    });
    expect(bad.fontSize, 13);
    expect(bad.scrollback, 10000);
  });

  test('ignores invalid enum, cursor, color and bool values', () async {
    final settings = await _settingsWith({
      'settings': jsonEncode({
        'themeMode': 'purple',
        'cursor': 'wobble',
        'accentColor': -1,
        'keepScreenOn': 'yes',
        'colorScheme': '',
        'fontFamily': '',
      }),
    });
    expect(settings.themeMode, ThemeMode.dark);
    expect(settings.cursor, 'block');
    expect(settings.accentColor, 0xFF4E9AF1);
    expect(settings.keepScreenOn, isTrue);
    expect(settings.colorScheme, 'Tabby Default');
    expect(settings.fontFamily, 'SourceCodePro');
  });

  test('keeps defaults for corrupt settings json', () async {
    final settings = await _settingsWith({'settings': 'not json'});
    expect(settings.locale, 'system');
    expect(settings.fontSize, 13);
    expect(settings.scrollback, 10000);
  });
}
