import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

/// A terminal color scheme in Tabby's format (fg, bg, cursor, 16 ANSI colors).
class ColorScheme16 {
  ColorScheme16({
    required this.name,
    required this.foreground,
    required this.background,
    required this.cursor,
    required this.colors,
  });

  final String name;
  final Color foreground;
  final Color background;
  final Color cursor;
  final List<Color> colors;

  bool get isDark => background.computeLuminance() < 0.4;

  static Color _parse(String hex) {
    var h = hex.trim().replaceFirst('#', '');
    if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
    if (h.length == 6) h = 'ff$h';
    if (h.length != 8) throw FormatException('Invalid color: $hex');
    return Color(int.parse(h, radix: 16));
  }

  factory ColorScheme16.fromJson(Map<String, dynamic> j) {
    final name = j['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('Color scheme has no name');
    }
    final colors = j['colors'];
    if (colors is! List || colors.length < 16) {
      throw FormatException('Color scheme "$name" needs 16 colors');
    }
    final fg = '${j['foreground'] ?? ''}';
    return ColorScheme16(
      name: name,
      foreground: _parse(fg),
      background: _parse('${j['background'] ?? ''}'),
      cursor: _parse('${j['cursor'] ?? fg}'),
      colors: colors.take(16).map((c) => _parse('$c')).toList(),
    );
  }

  TerminalTheme toTerminalTheme() => TerminalTheme(
        cursor: cursor,
        selection: foreground.withValues(alpha: 0.35),
        foreground: foreground,
        background: background,
        black: colors[0],
        red: colors[1],
        green: colors[2],
        yellow: colors[3],
        blue: colors[4],
        magenta: colors[5],
        cyan: colors[6],
        white: colors[7],
        brightBlack: colors[8],
        brightRed: colors[9],
        brightGreen: colors[10],
        brightYellow: colors[11],
        brightBlue: colors[12],
        brightMagenta: colors[13],
        brightCyan: colors[14],
        brightWhite: colors[15],
        searchHitBackground: const Color(0xFFFFFF2B),
        searchHitBackgroundCurrent: const Color(0xFF31FF26),
        searchHitForeground: const Color(0xFF000000),
      );
}

class ColorSchemes {
  ColorSchemes._();

  static List<ColorScheme16> all = [];

  /// Used when the asset is missing or every scheme failed to parse.
  static final ColorScheme16 fallback = ColorScheme16(
    name: 'Fallback',
    foreground: const Color(0xFFE0E0E0),
    background: const Color(0xFF101010),
    cursor: const Color(0xFFFFFFFF),
    colors: const [
      Color(0xFF000000), Color(0xFFCC0000), Color(0xFF4E9A06), Color(0xFFC4A000),
      Color(0xFF3465A4), Color(0xFF75507B), Color(0xFF06989A), Color(0xFFD3D7CF),
      Color(0xFF555753), Color(0xFFEF2929), Color(0xFF8AE234), Color(0xFFFCE94F),
      Color(0xFF729FCF), Color(0xFFAD7FA8), Color(0xFF34E2E2), Color(0xFFEEEEEC),
    ],
  );

  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/color_schemes.json');
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final loaded = <ColorScheme16>[];
      for (final entry in decoded) {
        try {
          if (entry is Map) {
            loaded.add(ColorScheme16.fromJson(Map<String, dynamic>.from(entry)));
          }
        } catch (_) {
          // Skip one broken scheme instead of failing app startup.
        }
      }
      if (loaded.isNotEmpty) all = loaded;
    } catch (_) {
      // Keep whatever we have; byName falls back to a built-in scheme.
    }
  }

  static ColorScheme16 byName(String? name) {
    if (all.isEmpty) return fallback;
    return all.firstWhere((s) => s.name == name, orElse: () => all.first);
  }
}
