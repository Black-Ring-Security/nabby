import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xterm/xterm.dart';

import 'color_schemes.dart';
import 'platform_info.dart';
import 'sftp_files.dart';

/// Global app settings, mirroring the relevant parts of Tabby's terminal config.
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs, {this.onSaveError}) {
    final raw = _prefs.getString(_key);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) _apply(decoded);
      } catch (_) {
        // Keep defaults; the raw value is left untouched until the next save.
      }
    }
  }

  static const _key = 'settings';
  final SharedPreferences _prefs;
  final VoidCallback? onSaveError;
  int _revision = 0;
  Future<void> _writes = Future.value();
  Map<String, dynamic>? _lastSaved;

  ThemeMode themeMode = ThemeMode.dark;
  String colorScheme = 'Tabby Default';
  double fontSize = 13;
  String fontFamily = 'SourceCodePro';
  String cursor = 'block';
  int scrollback = 10000;
  bool keepScreenOn = true;
  // Extra keys help on touch keyboards; off by default on desktop. A saved
  // preference (when present) still wins via _apply below.
  bool showExtraKeys = !isDesktopPlatform;
  bool vibrateOnBell = true;
  bool warnOnMultilinePaste = true;
  bool backgroundService = true;
  bool confirmClose = true;
  bool showHiddenFiles = false;
  FileSort fileSort = FileSort.name;
  int accentColor = 0xFF4E9AF1;

  /// 'system' follows the device language; otherwise an ISO language code.
  String locale = 'system';

  TerminalCursorType get cursorType => switch (cursor) {
    'underline' => TerminalCursorType.underline,
    'bar' => TerminalCursorType.verticalBar,
    _ => TerminalCursorType.block,
  };

  double? _number(dynamic v) {
    final n = v is num
        ? v.toDouble()
        : (v is String ? double.tryParse(v) : null);
    return n != null && n.isFinite ? n : null;
  }

  bool? _boolean(dynamic v) => v is bool ? v : null;

  void _apply(Map<String, dynamic> j) {
    // Parse and validate everything first, then assign, so a bad field cannot
    // leave the object half-updated.
    final theme = ThemeMode.values.firstWhere(
      (m) => m.name == j['themeMode'],
      orElse: () => themeMode,
    );
    final schemeName = j['colorScheme'];
    final scheme =
        schemeName is String &&
            schemeName.isNotEmpty &&
            (ColorSchemes.all.isEmpty ||
                ColorSchemes.all.any((s) => s.name == schemeName))
        ? schemeName
        : colorScheme;
    final size = _number(j['fontSize']);
    final font = j['fontFamily'];
    final cursorName = j['cursor'];
    final scroll = _number(j['scrollback']);
    final accent = _number(j['accentColor']);

    themeMode = theme;
    colorScheme = scheme;
    if (size != null) fontSize = size.clamp(6, 32).toDouble();
    if (font is String && const {'SourceCodePro', 'monospace'}.contains(font)) {
      fontFamily = font;
    }
    if (cursorName is String &&
        const {'block', 'underline', 'bar'}.contains(cursorName)) {
      cursor = cursorName;
    }
    if (scroll != null) scrollback = scroll.round().clamp(100, 1000000);
    keepScreenOn = _boolean(j['keepScreenOn']) ?? keepScreenOn;
    showExtraKeys = _boolean(j['showExtraKeys']) ?? showExtraKeys;
    vibrateOnBell = _boolean(j['vibrateOnBell']) ?? vibrateOnBell;
    warnOnMultilinePaste =
        _boolean(j['warnOnMultilinePaste']) ?? warnOnMultilinePaste;
    backgroundService = _boolean(j['backgroundService']) ?? backgroundService;
    confirmClose = _boolean(j['confirmClose']) ?? confirmClose;
    showHiddenFiles = _boolean(j['showHiddenFiles']) ?? showHiddenFiles;
    fileSort = FileSort.values.firstWhere(
      (v) => v.name == j['fileSort'],
      orElse: () => fileSort,
    );
    if (accent != null) {
      final n = accent.round();
      if (n >= 0 && n <= 0xFFFFFFFF) accentColor = n | 0xFF000000;
    }
    final loc = j['locale'];
    if (loc is String && const {'system', 'en', 'ar'}.contains(loc)) {
      locale = loc;
    }
  }

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    'colorScheme': colorScheme,
    'fontSize': fontSize,
    'fontFamily': fontFamily,
    'cursor': cursor,
    'scrollback': scrollback,
    'keepScreenOn': keepScreenOn,
    'showExtraKeys': showExtraKeys,
    'vibrateOnBell': vibrateOnBell,
    'warnOnMultilinePaste': warnOnMultilinePaste,
    'backgroundService': backgroundService,
    'confirmClose': confirmClose,
    'showHiddenFiles': showHiddenFiles,
    'fileSort': fileSort.name,
    'accentColor': accentColor,
    'locale': locale,
  };

  /// Applies settings from a backup file and persists them.
  Future<void> applyBackup(Map<String, dynamic> j) =>
      _save(() => _apply(j), reportFailure: true);

  Future<void> update(void Function(AppSettings s) change) =>
      _save(() => change(this));

  Future<void> _save(VoidCallback change, {bool reportFailure = false}) async {
    _lastSaved ??= toJson();
    final revision = ++_revision;
    change();
    final snapshot = toJson();
    // Keep controls responsive, but write complete snapshots in order. When
    // several quick changes fail, the previous UI state may itself be unsaved.
    final operation = _writes.then((_) async {
      try {
        if (!await _prefs.setString(_key, jsonEncode(snapshot))) {
          throw StateError('Settings write refused');
        }
        _lastSaved = snapshot;
      } catch (_) {
        if (revision == _revision) {
          _apply(_lastSaved!);
          notifyListeners();
          try {
            await _prefs.reload();
          } catch (_) {}
          if (!reportFailure) onSaveError?.call();
        }
        if (reportFailure) rethrow;
      }
    });
    _writes = operation.catchError((Object _) {});
    notifyListeners();
    return operation;
  }
}
