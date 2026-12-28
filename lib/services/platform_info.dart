import 'package:flutter/foundation.dart';

/// Test-only platform override. Widget tests run on a desktop host but
/// simulate the Android app (mocked Android channels), so the test support
/// code sets this to [TargetPlatform.android]. Always null in the real app,
/// where [defaultTargetPlatform] decides.
TargetPlatform? platformOverrideForTest;

TargetPlatform get _effectivePlatform =>
    platformOverrideForTest ?? defaultTargetPlatform;

/// Desktop form factors (Linux/Windows/macOS windowed apps).
bool get isDesktopPlatform =>
    _effectivePlatform == TargetPlatform.linux ||
    _effectivePlatform == TargetPlatform.windows ||
    _effectivePlatform == TargetPlatform.macOS;

/// Android is the only platform with Play in-app updates and the
/// foreground-service keepalive.
bool get isAndroidPlatform => _effectivePlatform == TargetPlatform.android;
