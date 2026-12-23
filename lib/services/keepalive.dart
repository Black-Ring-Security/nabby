import 'package:flutter/services.dart';

/// Bridge to the Android side: the foreground service that keeps SSH sockets
/// alive in the background, and session notifications.
class BackgroundKeepAlive {
  static const _channel = MethodChannel('nabby/keepalive');

  /// Include the language so changing it also refreshes a live notification.
  static const _stopped = (count: 0, language: 'system');
  static ({int count, String language}) _desired = _stopped;

  static ({int count, String language})? _applied;

  /// Only one sync loop runs at a time, so a slow start/stop can never
  /// overtake a newer request.
  static bool _syncing = false;

  /// [onDisconnectAll] runs when the user taps "Disconnect all" in the notification.
  static Future<void> init({required void Function() onDisconnectAll}) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'disconnectAll') onDisconnectAll();
    });
    // The notification action can arrive before Dart is initialized; consume
    // it now that the handler exists.
    try {
      final pending = await _channel.invokeMethod<String>(
        'consumePendingAction',
      );
      if (pending == 'disconnectAll') onDisconnectAll();
    } catch (_) {}
    // Resync: _applied is unknown, so the loop reconciles with _desired.
    await _sync();
  }

  /// [connections] is the number of open tabs/connection attempts; 0 stops
  /// the service. Call on every session change, not only when connected.
  static void update(
    int connections, {
    required bool enabled,
    String language = 'system',
  }) {
    _desired = enabled && connections > 0
        ? (count: connections, language: language)
        : _stopped;
    _sync();
  }

  /// Retries a foreground-service start Android refused while in the background.
  static void retry() {
    if (_applied != _desired) _sync();
  }

  static Future<void> _sync() async {
    if (_syncing) return; // the running loop picks up the new desired state
    _syncing = true;
    try {
      while (_applied != _desired) {
        final desired = _desired;
        try {
          if (desired.count > 0) {
            await _channel.invokeMethod('start', {
              'count': desired.count,
              'language': desired.language,
            });
            _applied = desired;
          } else {
            // Always send stop when the count reaches 0, even if a previous
            // start failed: the service may still be running from an attempt
            // whose result we never learned.
            await _channel.invokeMethod('stop');
            _applied = _stopped;
          }
        } catch (_) {
          // Unknown state: retry on the next update or when the app resumes.
          _applied = null;
          // If the desired state moved on meanwhile (e.g. to 0), try that
          // instead of giving up.
          if (desired == _desired) break;
        }
      }
    } finally {
      _syncing = false;
    }
  }

  /// Shows an alert notification, e.g. when a session drops while the app is in
  /// the background. Returns false when notifications are not allowed.
  static Future<bool> notifyDisconnect(String host, String language) async {
    try {
      return await _channel.invokeMethod<bool>('notify', {
            'host': host,
            'language': language,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's battery optimization screen so OEMs such as MIUI can be
  /// told not to suspend Nabby while an SSH session is active.
  static Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod('openBatterySettings');
    } catch (_) {}
  }
}
