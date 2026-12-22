import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';

/// Optional biometric / device-credential lock for the app.
///
/// The SSH sessions keep running while the UI is locked; only the screens are
/// covered. [locked] is true on cold start when the lock is enabled.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock(this._prefs) {
    enabled = _prefs.getBool(_key) ?? false;
    locked = enabled;
    WidgetsBinding.instance.addObserver(this);
  }

  static const _key = 'appLock';
  final SharedPreferences _prefs;
  final LocalAuthentication _auth = LocalAuthentication();

  bool enabled = false;
  bool locked = false;
  bool supported = true;
  bool _authenticating = false;
  static const _privacy = MethodChannel('nabby/privacy');
  bool _disposed = false;

  /// Keep sensitive views out of Android's recent-app screenshots, including
  /// the snapshot the system may take before a pause reaches the Dart UI.
  Future<void> syncScreenProtection() async {
    try {
      await _privacy.invokeMethod<void>('protectScreen', enabled);
    } on MissingPluginException {
      // No Android window in headless tests.
    } on PlatformException {
      debugPrint('Android could not set window protection');
    }
  }

  Future<void> refreshSupport() async {
    try {
      supported = await _auth.isDeviceSupported();
    } catch (_) {
      supported = false;
    }
    if (!_disposed) notifyListeners();
  }

  /// Always shows the system prompt (used to confirm enabling the lock).
  Future<bool> authenticate({String? reason}) async {
    if (_authenticating || _disposed) return false;
    _authenticating = true;
    try {
      return await _auth.authenticate(
        localizedReason: reason ?? 'Confirm it is you',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    } finally {
      _authenticating = false;
    }
  }

  Future<bool> unlock({String? reason}) async {
    if (!locked) return true;
    final ok = await authenticate(reason: reason);
    if (ok && !_disposed && !_inBackground) {
      locked = false;
      notifyListeners();
    }
    return !locked;
  }

  Future<void> setEnabled(bool value) async {
    if (!await _prefs.setBool(_key, value)) {
      throw StateError('App lock preference could not be saved');
    }
    enabled = value;
    locked = value && _inBackground;
    await syncScreenProtection();
    if (!_disposed) notifyListeners();
  }

  bool get _inBackground => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden || AppLifecycleState.paused => true,
    _ => false,
  };

  void lockNow() {
    if (!enabled || locked) return;
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');
    locked = true;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!enabled || locked) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      lockNow();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Covers the whole app (including pushed routes) while locked, without
/// destroying the navigation or terminal state underneath.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  bool _prompted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrompt());
  }

  Future<void> _maybePrompt() async {
    if (!mounted || _prompted) return;
    final lock = context.read<AppLock>();
    if (!lock.enabled || !lock.locked) return;
    _prompted = true;
    await lock.unlock(reason: AppLocalizations.of(context).confirmItIsYou);
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLock>();
    final locked = lock.enabled && lock.locked;
    final l10n = AppLocalizations.of(context);
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: AbsorbPointer(absorbing: locked, child: widget.child),
          ),
        ),
        if (locked)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 64,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.lockedTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(l10n.lockedSubtitle, textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed: () =>
                              lock.unlock(reason: l10n.confirmItIsYou),
                          icon: const Icon(Icons.fingerprint),
                          label: Text(l10n.unlock),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
