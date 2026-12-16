import 'package:flutter/services.dart';

/// Bridge to the Android side: the foreground service that keeps SSH sockets
/// alive in the background, and session notifications.
class BackgroundKeepAlive {
  static const _channel = MethodChannel('nabby/keepalive');

  /// Last requested service state (0 = stopped, otherwise the session count).
  static int _desired = 0;

  /// Count the service was last successfully synced to; null = unknown.
  static int? _applied;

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
      final pending = await _channel.invokeMethod<String>('consumePendingAction');
      if (pending == 'disconnectAll') onDisconnectAll();
    } catch (_) {}
    // Resync: _applied is unknown, so the loop reconciles with _desired.
    await _sync();
  }

  /// [connections] is the number of open tabs/connection attempts; 0 stops
  /// the service. Call on every session change, not only when connected.
  static void update(int connections, {required bool enabled}) {
    _desired = enabled && connections > 0 ? connections : 0;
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
          if (desired > 0) {
            await _channel.invokeMethod('start', {'count': desired});
            _applied = desired;
          } else {
            // Always send stop when the count reaches 0, even if a previous
            // start failed: the service may still be running from an attempt
            // whose result we never learned.
            await _channel.invokeMethod('stop');
            _applied = 0;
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
  static Future<bool> notify(String title, String text) async {
    try {
      return await _channel.invokeMethod<bool>('notify', {
            'title': title,
            'text': text,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
