import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/color_schemes.dart';

Map<String, dynamic> valid({String name = 'Test'}) => {
      'name': name,
      'foreground': '#ffffff',
      'background': '#000000',
      'cursor': '#ff0000',
      'colors': List.generate(16, (i) => i == 0 ? '#abc' : '#112233'),
    };

void main() {
  tearDown(() => ColorSchemes.all = []);

  test('parses 3, 6 and 8 digit colors', () {
    final s = ColorScheme16.fromJson({
      ...valid(),
      'foreground': '#abc',
      'background': '#112233',
      'cursor': '#80112233',
    });
    expect(s.foreground, const Color(0xFFAABBCC));
    expect(s.background, const Color(0xFF112233));
    expect(s.cursor, const Color(0x80112233));
    expect(s.colors.length, 16);
  });

  test('rejects malformed schemes', () {
    expect(() => ColorScheme16.fromJson({...valid(), 'name': ''}),
        throwsFormatException);
    expect(() => ColorScheme16.fromJson({...valid(), 'foreground': '#12'}),
        throwsFormatException);
    expect(() => ColorScheme16.fromJson({...valid(), 'colors': ['#fff']}),
        throwsFormatException);
  });

  test('byName falls back safely', () {
    expect(ColorSchemes.byName('missing').name, 'Fallback');
    ColorSchemes.all = [
      ColorScheme16.fromJson(valid(name: 'A')),
      ColorScheme16.fromJson(valid(name: 'B')),
    ];
    expect(ColorSchemes.byName('B').name, 'B');
    expect(ColorSchemes.byName('nope').name, 'A');
  });
}
