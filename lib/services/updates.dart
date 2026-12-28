import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:provider/provider.dart';

import '../ui/dialogs.dart';
import 'platform_info.dart';
import 'session.dart';

/// Automatic checks never take focus from a terminal or an SSH prompt.
/// The Review action requests fresh Play state before starting any flow.
class Updates {
  static bool _busy = false;

  static Future<void> check({bool manual = false}) async {
    // Play in-app updates exist only on Android; desktop has no checker.
    if (!isAndroidPlatform) return;
    final strings = dialogStrings;
    if (strings == null) return;
    if (_busy) {
      if (manual) toast(strings.updateBusy);
      return;
    }
    _busy = true;
    try {
      final AppUpdateInfo info;
      try {
        info = await InAppUpdate.checkForUpdate().timeout(
          const Duration(seconds: 20),
        );
      } on PlatformException {
        if (manual) toast(strings.updatesViaPlay);
        return;
      } catch (_) {
        if (manual) toast(strings.updateCheckFailed);
        return;
      }

      final l10n = dialogStrings;
      if (l10n == null) return;
      switch (info.installStatus) {
        case InstallStatus.downloaded:
          if (manual) {
            await _restart(downloaded: true);
          } else {
            _offerReview(ready: true);
          }
          return;
        case InstallStatus.downloading:
        case InstallStatus.pending:
        case InstallStatus.installing:
          if (manual) toast(l10n.updateBusy);
          return;
        default:
          break;
      }

      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        if (manual) {
          toast(switch (info.updateAvailability) {
            UpdateAvailability.updateNotAvailable => l10n.updateLatest,
            UpdateAvailability.developerTriggeredUpdateInProgress =>
              l10n.updateBusy,
            _ => l10n.updateCheckFailed,
          });
        }
        return;
      }
      if (!manual) {
        _offerReview(ready: false);
        return;
      }
      if (info.flexibleUpdateAllowed) {
        if (!await confirm(
          l10n.updateAvailable,
          l10n.updateInBackground,
          ok: l10n.updateDownload,
        )) {
          return;
        }
        // The Android plugin completes this future *after* DOWNLOADED.
        // Listening for that event only after success misses it.
        final result = await InAppUpdate.startFlexibleUpdate();
        if (result == AppUpdateResult.success) {
          _offerReview(ready: true);
        } else if (result == AppUpdateResult.inAppUpdateFailed) {
          toast(l10n.updateFailed);
        }
      } else if (info.immediateUpdateAllowed) {
        await _restart(downloaded: false);
      } else {
        toast(l10n.updateOnPlay);
      }
    } catch (_) {
      toast(strings.updateFailed);
    } finally {
      _busy = false;
    }
  }

  static void _offerReview({required bool ready}) {
    final l10n = dialogStrings;
    if (l10n == null) return;
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(ready ? l10n.updateReady : l10n.updateAvailable),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.updateReview,
          onPressed: () => unawaited(check(manual: true)),
        ),
      ),
    );
  }

  static Future<void> _restart({required bool downloaded}) async {
    final context = navigatorKey.currentContext;
    final l10n = dialogStrings;
    if (context == null || l10n == null) return;
    final openTabs = context.read<SessionManager>().sessions.isNotEmpty;
    if (!await confirm(
      downloaded ? l10n.updateReady : l10n.updateAvailable,
      openTabs ? l10n.updateRestartWithTabs : l10n.updateRestart,
      ok: l10n.restart,
    )) {
      return;
    }
    if (downloaded) {
      await InAppUpdate.completeFlexibleUpdate().timeout(
        const Duration(seconds: 20),
      );
    } else {
      final result = await InAppUpdate.performImmediateUpdate();
      if (result == AppUpdateResult.inAppUpdateFailed) toast(l10n.updateFailed);
    }
  }
}
