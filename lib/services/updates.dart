import 'dart:async';

import 'package:flutter/services.dart';
import 'package:in_app_update/in_app_update.dart';

import '../ui/dialogs.dart';

/// Google Play in-app updates. Play also auto-updates the app; this tells users
/// who opened the app that a new version is ready and installs it in place.
/// Does nothing for installs that did not come from Google Play.
class Updates {
  static bool _checking = false;
  static bool _updating = false;
  static StreamSubscription<InstallStatus>? _installSub;

  static Future<void> check({bool manual = false}) async {
    if (_checking) {
      if (manual) toast('Already checking for updates');
      return;
    }
    _checking = true;
    AppUpdateInfo info;
    try {
      info = await InAppUpdate.checkForUpdate();
    } on PlatformException {
      if (manual) toast('Updates are delivered through Google Play');
      return;
    } catch (_) {
      if (manual) toast('Could not check for updates');
      return;
    } finally {
      _checking = false;
    }

    switch (info.installStatus) {
      case InstallStatus.downloaded:
        await _promptRestart();
        return;
      case InstallStatus.downloading:
      case InstallStatus.pending:
      case InstallStatus.installing:
        _listenForInstall();
        if (manual) toast('An update is already downloading');
        return;
      default:
        break;
    }

    if (info.updateAvailability != UpdateAvailability.updateAvailable) {
      if (manual) toast('You are on the latest version');
      return;
    }
    if (_updating) {
      if (manual) toast('An update is already in progress');
      return;
    }
    if (info.flexibleUpdateAllowed) {
      if (!await confirm(
          'Update available',
          'Download the update in the background? You can keep using Nabby '
              'and restart when it is ready.',
          ok: 'Download')) {
        return;
      }
      try {
        final result = await InAppUpdate.startFlexibleUpdate();
        _handleResult(result, flexible: true);
      } catch (_) {
        toast('Update download failed');
      }
    } else if (info.immediateUpdateAllowed) {
      if (!await confirm(
          'Update available', 'Install the update now? Nabby will restart.',
          ok: 'Update')) {
        return;
      }
      try {
        final result = await InAppUpdate.performImmediateUpdate();
        _handleResult(result);
      } catch (_) {
        toast('Update failed');
      }
    } else if (manual) {
      toast('An update is available on Google Play');
    }
  }

  static void _handleResult(AppUpdateResult result, {bool flexible = false}) {
    switch (result) {
      case AppUpdateResult.success:
        if (flexible) {
          _updating = true;
          _listenForInstall();
          toast('Downloading update…');
        }
      case AppUpdateResult.userDeniedUpdate:
        _updating = false;
      case AppUpdateResult.inAppUpdateFailed:
        _updating = false;
        toast('Update failed. Try again from Google Play.');
    }
  }

  static void _listenForInstall() {
    if (_installSub != null) return;
    try {
      _installSub = InAppUpdate.installUpdateListener.listen(
        (status) {
          switch (status) {
            case InstallStatus.downloaded:
              _installSub?.cancel();
              _installSub = null;
              _updating = false;
              unawaited(_promptRestart());
            case InstallStatus.failed:
            case InstallStatus.canceled:
              _installSub?.cancel();
              _installSub = null;
              _updating = false;
              toast(status == InstallStatus.failed
                  ? 'Update download failed'
                  : 'Update cancelled');
            default:
              break;
          }
        },
        onError: (_) {
          _installSub?.cancel();
          _installSub = null;
          _updating = false;
        },
      );
    } catch (_) {
      _installSub = null;
    }
  }

  static Future<void> _promptRestart() async {
    if (!await confirm(
        'Update ready', 'The update has been downloaded. Restart Nabby now?',
        ok: 'Restart')) {
      return;
    }
    try {
      await InAppUpdate.completeFlexibleUpdate();
    } catch (_) {
      toast('Could not install the update. Open Google Play to finish.');
    }
  }
}
