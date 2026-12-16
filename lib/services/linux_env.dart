import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/profile.dart';

/// Status of the embedded Ubuntu (proot-distro style) environment.
enum LinuxEnvStatus { checking, missing, installing, ready, failed }

/// One installable / downloadable requirement shown with a checkbox.
enum LinuxInstallStepState { pending, running, done, skipped, failed }

class LinuxInstallStep {
  LinuxInstallStep({
    required this.id,
    required this.label,
    this.state = LinuxInstallStepState.pending,
  });

  final String id;
  final String label;
  LinuxInstallStepState state;
}

/// Manages Nabby's embedded Ubuntu rootfs under app `$HOME`, using proot
/// binaries shipped as `jniLibs` (`libproot.so`) so Android 10+ can exec them.
///
/// Layout:
/// ```
/// $HOME/linux/
///   rootfs/ubuntu/   # extracted Ubuntu noble
///   cache/           # downloaded tarballs (resumable)
/// nativeLibraryDir/
///   libproot.so, libproot-loader.so, libtalloc.so, …
/// ```
class LinuxEnvService extends ChangeNotifier {
  LinuxEnvService();

  static const _channel = MethodChannel('nabby/linux_env');
  static const _prootDistroVersion = 'v4.18.0';
  static const _ubuntuCodename = 'noble';

  /// Official proot-distro Ubuntu rootfs tarballs (same as Termux).
  static const _rootfsUrls = {
    'aarch64':
        'https://github.com/termux/proot-distro/releases/download/$_prootDistroVersion/ubuntu-$_ubuntuCodename-aarch64-pd-$_prootDistroVersion.tar.xz',
    'arm':
        'https://github.com/termux/proot-distro/releases/download/$_prootDistroVersion/ubuntu-$_ubuntuCodename-arm-pd-$_prootDistroVersion.tar.xz',
    'x86_64':
        'https://github.com/termux/proot-distro/releases/download/$_prootDistroVersion/ubuntu-$_ubuntuCodename-x86_64-pd-$_prootDistroVersion.tar.xz',
  };

  static const _rootfsSha256 = {
    'aarch64':
        '91acaa786b8e2fbba56a9fd0f8a1188cee482b5c7baeed707b29ddaa9a294daa',
    'arm': '2afb7e1ff17983fa2cf4c57edeea6be427ffb0359d8628b24a147b4c8aa276d5',
    'x86_64':
        '3a769bce23985effb504140d43b6ddd73dac9e261d1932894afa31de81e45414',
  };

  LinuxEnvStatus status = LinuxEnvStatus.checking;
  String? error;
  String progressLabel = '';
  double progress = 0;
  String? abi;
  String? nativeLibraryDir;
  Directory? _home;
  Directory? _root;
  final List<LinuxInstallStep> steps = [];

  // install/uninstall/launch repair are serialized through this tail; each
  // operation owns the status while it runs.
  Future<void> _operationTail = Future<void>.value();
  bool _installInFlight = false;
  bool _uninstallInFlight = false;
  bool _cancelRequested = false;
  bool? _killOnExitSupported;

  static const _execRepairVersion = '2';
  static const _extractProgressEntries = 25;
  static const _connectTimeout = Duration(seconds: 30);
  static const _idleTimeout = Duration(seconds: 60);

  /// App private home directory (shown as `$HOME` in the UI).
  Directory get homeDir => _home!;

  /// Resolved `$HOME` path when [refresh] has run; otherwise null.
  String? get homePath => _home?.path;

  /// Test-only: set `$HOME` without touching path_provider / platform channels.
  @visibleForTesting
  void debugSetHomeForTest(Directory home) {
    _home = home;
    _root = Directory('${home.path}/linux');
  }

  Directory get root => _root!;
  Directory get rootfsDir => Directory('${root.path}/rootfs/ubuntu');
  Directory get cacheDir => Directory('${root.path}/cache');
  File get markerFile => File('${root.path}/ubuntu.ready');

  File get _execRepairMarker => File('${root.path}/.execbits-repair');

  File get prootBin {
    final dir = nativeLibraryDir;
    if (dir == null || dir.isEmpty) {
      return File('${root.path}/prefix/bin/proot'); // legacy fallback
    }
    return File('$dir/libproot.so');
  }

  File get prootLoader {
    final dir = nativeLibraryDir ?? '';
    return File('$dir/libproot-loader.so');
  }

  bool get isReady => status == LinuxEnvStatus.ready;

  bool get hasNativeProot =>
      nativeLibraryDir != null &&
      nativeLibraryDir!.isNotEmpty &&
      File('${nativeLibraryDir!}/libproot.so').existsSync();

  /// Rewrites absolute app paths to `$HOME/…` for user-facing messages.
  String displayPath(String absolute) {
    final home = _home;
    if (home == null) return absolute;
    final prefix = home.path;
    if (absolute == prefix || absolute.startsWith('$prefix/')) {
      return '\$HOME${absolute.substring(prefix.length)}';
    }
    return absolute;
  }

  void _resetSteps() {
    steps
      ..clear()
      ..addAll([
        LinuxInstallStep(id: 'proot', label: 'proot runtime (bundled)'),
        LinuxInstallStep(id: 'ubuntu-download', label: 'Ubuntu rootfs download'),
        LinuxInstallStep(id: 'ubuntu-extract', label: 'Extract Ubuntu'),
      ]);
  }

  void _setStep(String id, LinuxInstallStepState state) {
    for (final s in steps) {
      if (s.id == id) {
        s.state = state;
        break;
      }
    }
    notifyListeners();
  }

  /// Cancels a running [install] at the next safe point (chunk boundary,
  /// between steps). Resumable partial downloads are kept.
  void cancelInstall() {
    _cancelRequested = true;
  }

  void _throwIfCancelled() {
    if (_cancelRequested) throw const _InstallCancelled();
  }

  /// Chains [action] behind any running install/uninstall/repair.
  Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _operationTail = _operationTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> refresh() async {
    // An install/uninstall owns status and steps; never downgrade it.
    if (_installInFlight || _uninstallInFlight) return;
    status = LinuxEnvStatus.checking;
    error = null;
    notifyListeners();
    try {
      await _prepare();
      // An install may have started while paths were resolving.
      if (_installInFlight || _uninstallInFlight) return;
      _resetSteps();
      await _markCachedSteps();
      if (_installInFlight || _uninstallInFlight) return;
      if (await markerFile.exists() &&
          await Directory('${rootfsDir.path}/etc').exists() &&
          hasNativeProot) {
        status = LinuxEnvStatus.ready;
        for (final s in steps) {
          s.state = LinuxInstallStepState.done;
        }
      } else if (!hasNativeProot) {
        status = LinuxEnvStatus.failed;
        error =
            'Bundled proot runtime missing (libproot.so). Reinstall the app.';
      } else {
        status = LinuxEnvStatus.missing;
      }
    } catch (e) {
      if (_installInFlight || _uninstallInFlight) return;
      status = LinuxEnvStatus.failed;
      error = _friendlyError(e);
    }
    notifyListeners();
  }

  /// Resolves app paths, ABI and native library dir without touching status.
  Future<void> _prepare() async {
    _home = await getApplicationSupportDirectory();
    _root = Directory('${_home!.path}/linux');
    abi = await _detectAbi();
    nativeLibraryDir = await _nativeLibDir();
  }

  Future<String?> _nativeLibDir() async {
    try {
      return await _channel.invokeMethod<String>('getNativeLibraryDir');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _readMarker() async {
    try {
      if (!await markerFile.exists()) return null;
      final decoded = jsonDecode(await markerFile.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _markCachedSteps() async {
    if (hasNativeProot) {
      _setStep('proot', LinuxInstallStepState.done);
    }
    final arch = abi ?? await _detectAbi();
    final tarball = File(
      '${cacheDir.path}/ubuntu-$_ubuntuCodename-$arch.tar.xz',
    );
    final expected = _rootfsSha256[arch];
    if (await tarball.exists() && expected != null) {
      // A verified checksum recorded in the marker avoids re-hashing the
      // whole tarball on every refresh.
      final marker = await _readMarker();
      final length = await tarball.length();
      if (marker?['tarballSha256'] == expected &&
          marker?['tarballSize'] == length) {
        _setStep('ubuntu-download', LinuxInstallStepState.done);
      } else {
        try {
          if (await _fileSha256(tarball) == expected) {
            _setStep('ubuntu-download', LinuxInstallStepState.done);
            // Remember the verification so older installs stop re-hashing.
            if (marker != null) {
              marker['tarballSha256'] = expected;
              marker['tarballSize'] = length;
              try {
                await markerFile.writeAsString(jsonEncode(marker));
              } catch (_) {}
            }
          }
        } catch (_) {
          // Unreadable cache: leave the step pending, install re-downloads.
        }
      }
    }
    if (await Directory('${rootfsDir.path}/etc').exists()) {
      _setStep('ubuntu-extract', LinuxInstallStepState.done);
    }
  }

  Future<String> _detectAbi() async {
    try {
      final v = await _channel.invokeMethod<String>('getAbi');
      // Return the raw ABI: callers check it against _rootfsUrls and show a
      // clear "unsupported CPU architecture" error instead of guessing.
      if (v != null && v.isNotEmpty) return v;
    } catch (_) {}
    return 'aarch64';
  }

  String _friendlyError(Object e) {
    final raw = e.toString();
    final home = _home?.path;
    if (home == null || home.isEmpty) return raw;
    return raw.split(home).join('\$HOME');
  }

  /// Downloads + extracts Ubuntu rootfs into `$HOME/linux` (proot is bundled).
  ///
  /// Serialized against [uninstall] and [ensureLaunchReady]; status stays
  /// [LinuxEnvStatus.installing] for the whole operation.
  Future<void> install({http.Client? client}) =>
      _serialize(() => _install(client: client));

  Future<void> _install({http.Client? client}) async {
    final httpClient = client ?? http.Client();
    _installInFlight = true;
    _cancelRequested = false;
    status = LinuxEnvStatus.installing;
    error = null;
    progress = 0;
    progressLabel = 'Preparing…';
    notifyListeners();
    try {
      await _prepare();
      if (_root == null || _home == null) {
        throw StateError('linux home not initialized');
      }
      if (!hasNativeProot) {
        throw StateError(
          'Bundled proot runtime missing. Reinstall Nabby from Play/GitHub.',
        );
      }
      final arch = abi ?? await _detectAbi();
      if (!_rootfsUrls.containsKey(arch)) {
        throw StateError('Unsupported CPU architecture: $arch');
      }

      _resetSteps();
      _setStep('proot', LinuxInstallStepState.done);
      await cacheDir.create(recursive: true);
      await Directory('${root.path}/tmp').create(recursive: true);
      await Directory('${root.path}/l2s').create(recursive: true);

      _throwIfCancelled();
      final tarball = File(
        '${cacheDir.path}/ubuntu-$_ubuntuCodename-$arch.tar.xz',
      );
      progressLabel = 'Downloading Ubuntu $_ubuntuCodename…';
      progress = 0.1;
      _setStep('ubuntu-download', LinuxInstallStepState.running);
      notifyListeners();
      await _downloadFile(
        _rootfsUrls[arch]!,
        tarball,
        expectedSha256: _rootfsSha256[arch],
        client: httpClient,
        onProgress: (p) {
          progress = 0.1 + p * 0.7;
          notifyListeners();
        },
      );
      _throwIfCancelled();
      _setStep('ubuntu-download', LinuxInstallStepState.done);

      progressLabel = 'Extracting Ubuntu…';
      progress = 0.85;
      _setStep('ubuntu-extract', LinuxInstallStepState.running);
      notifyListeners();
      await _extractRootfs(tarball);
      _throwIfCancelled();
      _setStep('ubuntu-extract', LinuxInstallStepState.done);

      await markerFile.parent.create(recursive: true);
      await markerFile.writeAsString(
        jsonEncode({
          'distro': 'ubuntu',
          'codename': _ubuntuCodename,
          'abi': arch,
          'prootDistro': _prootDistroVersion,
          'proot': 'jniLibs/libproot.so',
          'home': '\$HOME/linux',
          'tarballSha256': _rootfsSha256[arch],
          'tarballSize': await tarball.length(),
          'installedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );

      progress = 1;
      progressLabel = 'Ready';
      status = LinuxEnvStatus.ready;
      notifyListeners();
    } on _InstallCancelled {
      status = LinuxEnvStatus.missing;
      error = null;
      progress = 0;
      progressLabel = 'Cancelled';
      for (final s in steps) {
        if (s.state == LinuxInstallStepState.running) {
          s.state = LinuxInstallStepState.pending;
        }
      }
      notifyListeners();
      rethrow;
    } catch (e) {
      _reportFailure(e);
      rethrow;
    } finally {
      _installInFlight = false;
      _cancelRequested = false;
      if (client == null) httpClient.close();
    }
  }

  void _reportFailure(Object e) {
    status = LinuxEnvStatus.failed;
    error = _friendlyError(e);
    progressLabel = 'Failed';
    for (final s in steps) {
      if (s.state == LinuxInstallStepState.running) {
        s.state = LinuxInstallStepState.failed;
      }
    }
    notifyListeners();
  }

  Future<String> _fileSha256(File file) {
    final path = file.path;
    // Hashing a 200–400 MB tarball blocks the UI isolate; run it off-thread.
    return Isolate.run(() => _fileSha256Sync(path));
  }

  static String _fileSha256Sync(String path) {
    final digest = AccumulatorSink<Digest>();
    final hash = sha256.startChunkedConversion(digest);
    final raf = File(path).openSync();
    try {
      while (true) {
        final chunk = raf.readSync(1 << 20);
        if (chunk.isEmpty) break;
        hash.add(chunk);
      }
    } finally {
      raf.closeSync();
    }
    hash.close();
    return digest.events.single.toString();
  }

  /// Downloads [url] to [dest], skipping when checksum matches and resuming
  /// partial `.partial` files via HTTP Range when the server allows it.
  ///
  /// Connect and idle timeouts are enforced; [cancelInstall] aborts at the
  /// next chunk. Non-2xx bodies are drained so the connection is reusable.
  Future<void> _downloadFile(
    String url,
    File dest, {
    String? expectedSha256,
    required http.Client client,
    void Function(double progress)? onProgress,
  }) async {
    _throwIfCancelled();
    if (await dest.exists()) {
      if (expectedSha256 != null) {
        try {
          if (await _fileSha256(dest) == expectedSha256) {
            onProgress?.call(1);
            return;
          }
        } catch (_) {}
        await dest.delete();
      } else if (await dest.length() > 1024) {
        onProgress?.call(1);
        return;
      }
    }

    final partial = File('${dest.path}.partial');
    var existing = 0;
    if (await partial.exists()) {
      existing = await partial.length();
    }

    final req = http.Request('GET', Uri.parse(url));
    if (existing > 0) {
      req.headers['Range'] = 'bytes=$existing-';
    }
    final http.StreamedResponse res;
    try {
      res = await client.send(req).timeout(_connectTimeout);
    } on TimeoutException {
      throw StateError('Download timed out connecting to $url');
    }

    var append = false;
    if (res.statusCode == 206) {
      append = existing > 0;
    } else if (res.statusCode == 200) {
      existing = 0;
      append = false;
      if (await partial.exists()) await partial.delete();
    } else if (res.statusCode == 416 && existing > 0) {
      await _drainResponse(res);
      if (await dest.exists()) await dest.delete();
      await partial.rename(dest.path);
      if (expectedSha256 != null) {
        final got = await _fileSha256(dest);
        if (got != expectedSha256) {
          await dest.delete();
          throw StateError(
            'Checksum mismatch for ${displayPath(dest.path)}\n'
            'expected $expectedSha256\ngot $got',
          );
        }
      }
      onProgress?.call(1);
      return;
    } else {
      await _drainResponse(res);
      throw StateError('Download failed (${res.statusCode}): $url');
    }

    final totalHeader = res.contentLength ?? 0;
    final total =
        append && totalHeader > 0 ? existing + totalHeader : totalHeader;
    final sink = partial.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    var received = existing;
    try {
      await for (final chunk in res.stream.timeout(_idleTimeout)) {
        _throwIfCancelled();
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();

      if (await dest.exists()) await dest.delete();
      await partial.rename(dest.path);

      if (expectedSha256 != null) {
        final got = await _fileSha256(dest);
        if (got != expectedSha256) {
          await dest.delete();
          throw StateError(
            'Checksum mismatch for ${displayPath(dest.path)}\n'
            'expected $expectedSha256\ngot $got',
          );
        }
      }
      onProgress?.call(1);
    } on TimeoutException {
      try {
        await sink.close();
      } catch (_) {}
      throw StateError(
        'Download stalled for ${_idleTimeout.inSeconds}s: $url',
      );
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _drainResponse(http.StreamedResponse res) async {
    try {
      await res.stream.drain<void>().timeout(const Duration(seconds: 10));
    } catch (_) {
      // Error body could not be read; the status code is reported anyway.
    }
  }

  /// Extracts Ubuntu with the Dart `archive` package (no native busybox tar).
  Future<void> _extractRootfs(File tarball) async {
    final rootfsParent = Directory('${root.path}/rootfs');
    await rootfsParent.create(recursive: true);
    final staging = Directory('${rootfsParent.path}/_extract');
    final backup = Directory('${rootfsParent.path}/_backup');

    if (await staging.exists()) await staging.delete(recursive: true);
    await _checkFreeSpace(tarball);
    await staging.create(recursive: true);

    try {
      progressLabel = 'Extracting Ubuntu…';
      progress = 0.85;
      notifyListeners();
      await _extractToStaging(tarball, staging);
      _throwIfCancelled();

      // The tarball may wrap everything in one top-level directory.
      Directory source = staging;
      if (!await Directory('${staging.path}/etc').exists()) {
        final kids = staging.listSync();
        if (kids.length == 1 &&
            kids.first is Directory &&
            await Directory('${kids.first.path}/etc').exists()) {
          source = kids.first as Directory;
        }
      }
      if (!await Directory('${source.path}/etc').exists()) {
        throw StateError(
          'Ubuntu rootfs looks incomplete (no /etc). Try reinstalling.',
        );
      }

      // Swap atomically: old rootfs -> backup, staged -> rootfs, drop backup.
      if (await backup.exists()) await backup.delete(recursive: true);
      final hadOld = await rootfsDir.exists();
      if (hadOld) await rootfsDir.rename(backup.path);
      try {
        await source.rename(rootfsDir.path);
      } catch (_) {
        if (hadOld &&
            await backup.exists() &&
            !await rootfsDir.exists()) {
          try {
            await backup.rename(rootfsDir.path);
          } catch (_) {}
        }
        rethrow;
      }
      if (hadOld && await backup.exists()) {
        try {
          await backup.delete(recursive: true);
        } catch (_) {}
      }

      // Dart/archive extract often drops +x; proot then errors:
      // "'/usr/bin/env' is not executable". The old marker belongs to the
      // previous rootfs, so force a repair of the fresh one. A failure here
      // is retried by ensureLaunchReady(), the rootfs itself is installed.
      try {
        await fixRootfsExecBits(force: true);
      } catch (_) {}
      progress = 0.97;
      notifyListeners();
    } finally {
      if (await staging.exists()) {
        try {
          await staging.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Extracts on a worker isolate so the UI can repaint and show progress.
  Future<void> _extractToStaging(File tarball, Directory staging) async {
    final port = ReceivePort();
    final done = Completer<void>();
    Isolate? isolate;
    StreamSubscription? sub;
    try {
      isolate = await Isolate.spawn(
        _extractRootfsWorker,
        <Object?>[tarball.path, staging.path, port.sendPort],
        onExit: port.sendPort,
        onError: port.sendPort,
        errorsAreFatal: true,
        debugName: 'nabby-rootfs-extract',
      );
      sub = port.listen((message) {
        if (message == null) {
          if (!done.isCompleted) {
            done.completeError(
              StateError('Ubuntu extraction stopped unexpectedly.'),
            );
          }
          return;
        }
        if (message is! List || message.isEmpty) return;
        switch (message[0]) {
          case 'progress':
            final entries = message.length > 1 ? message[1] as int? ?? 0 : 0;
            final fraction = entries / 2000;
            progress = 0.85 + (fraction > 1 ? 1.0 : fraction) * 0.1;
            progressLabel = 'Extracting Ubuntu… ($entries entries)';
            notifyListeners();
          case 'done':
            if (!done.isCompleted) done.complete();
          case 'error':
            if (!done.isCompleted) {
              done.completeError(StateError(
                'Extract failed for ${displayPath(tarball.path)}: '
                '${message.length > 1 ? message[1] : 'unknown error'}',
              ));
            }
          default:
            // Uncaught isolate error: [error, stackTrace].
            if (!done.isCompleted) {
              done.completeError(
                StateError('Extract failed: ${message.first}'),
              );
            }
        }
      });
      await done.future;
    } finally {
      await sub?.cancel();
      port.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }

  static Future<void> _extractRootfsWorker(List<Object?> args) async {
    final tarballPath = args[0] as String;
    final stagingPath = args[1] as String;
    final port = args[2] as SendPort;
    var entries = 0;
    try {
      await extractFileToDisk(
        tarballPath,
        stagingPath,
        throwOnError: true,
        // The tarball is fetched over HTTPS with a pinned SHA-256; Ubuntu
        // needs absolute symlinks (update-alternatives and friends).
        allowAbsoluteSymlinks: true,
        callback: (_) {
          entries++;
          if (entries % _extractProgressEntries == 0) {
            port.send(<Object?>['progress', entries]);
          }
        },
      );
      port.send(<Object?>['done', entries]);
    } catch (e) {
      port.send(<Object?>['error', e.toString()]);
    }
  }

  Future<void> _checkFreeSpace(File tarball) async {
    final available = await _availableBytes(root.path);
    if (available == null) return; // df unavailable: let extraction report
    final tarLength = await tarball.length();
    var needed = tarLength * 6;
    if (needed < 512 * 1024 * 1024) needed = 512 * 1024 * 1024;
    // During the swap both the old and the new rootfs exist.
    if (await rootfsDir.exists()) needed *= 2;
    if (available < needed) {
      throw StateError(
        'Not enough free space: need about ${_formatBytes(needed)}, only '
        '${_formatBytes(available)} available under '
        '${displayPath(root.path)}.',
      );
    }
  }

  Future<int?> _availableBytes(String path) async {
    try {
      final res = await Process.run('df', ['-k', path]);
      if (res.exitCode != 0) return null;
      final lines = (res.stdout as String).trim().split('\n');
      if (lines.length < 2) return null;
      final cols = lines.last.trim().split(RegExp(r'\s+'));
      if (cols.length < 4) return null;
      final kb = int.tryParse(cols[3]);
      return kb == null ? null : kb * 1024;
    } catch (_) {
      return null;
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1 << 30) {
      return '${(bytes / (1 << 30)).toStringAsFixed(1)} GiB';
    }
    return '${(bytes / (1 << 20)).toStringAsFixed(0)} MiB';
  }

  Future<void> _chmodX(String path) async {
    try {
      await _channel.invokeMethod('chmodX', {'path': path});
    } catch (_) {
      try {
        await Process.run('chmod', ['755', path]);
      } catch (_) {}
    }
  }

  Future<void> _chmodTree(String path) async {
    try {
      final ok = await _channel.invokeMethod<bool>('chmodTree', {'path': path});
      if (ok == true) return;
    } catch (_) {}
    final dir = Directory(path);
    if (!await dir.exists()) return;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) await _chmodX(entity.path);
    }
  }

  /// Restore execute bits on guest binaries.
  ///
  /// Runs at most once per rootfs/version: a marker records the completed
  /// repair, so launches stay cheap. [force] repairs a freshly extracted
  /// rootfs even when an old marker is still around.
  Future<void> fixRootfsExecBits({bool force = false}) async {
    if (!force && await _hasExecRepairMarker()) return;
    const dirs = [
      'bin',
      'sbin',
      'usr/bin',
      'usr/sbin',
      'usr/local/bin',
      'usr/local/sbin',
      'lib',
      'lib64',
      'usr/lib',
      'usr/lib64',
      'usr/libexec',
      'lib/aarch64-linux-gnu',
      'lib/arm-linux-gnueabihf',
      'lib/x86_64-linux-gnu',
      'usr/lib/aarch64-linux-gnu',
      'usr/lib/arm-linux-gnueabihf',
      'usr/lib/x86_64-linux-gnu',
    ];
    String rootfs;
    try {
      rootfs = await rootfsDir.resolveSymbolicLinks();
    } catch (_) {
      rootfs = rootfsDir.absolute.path;
    }
    final seen = <String>[];
    for (final rel in dirs) {
      final d = Directory('${rootfsDir.path}/$rel');
      if (!await d.exists()) continue;
      String real;
      try {
        real = await d.resolveSymbolicLinks();
      } catch (_) {
        continue;
      }
      // Never chmod outside the rootfs, and skip aliases (/bin -> /usr/bin)
      // and trees already covered by an earlier parent.
      if (real != rootfs && !real.startsWith('$rootfs/')) continue;
      if (seen.any((kept) => real == kept || real.startsWith('$kept/'))) {
        continue;
      }
      seen.add(real);
      await _chmodTree(real);
    }
    for (final rel in [
      'usr/bin/env',
      'bin/bash',
      'bin/sh',
      'usr/bin/bash',
      'usr/bin/dash',
    ]) {
      final f = File('${rootfsDir.path}/$rel');
      if (await f.exists()) await _chmodX(f.path);
    }
    try {
      await _execRepairMarker.writeAsString(_execRepairVersion, flush: true);
    } catch (_) {
      // Repair still succeeded; the next launch simply repeats it.
    }
  }

  Future<bool> _hasExecRepairMarker() async {
    try {
      if (!await _execRepairMarker.exists()) return false;
      return await _execRepairMarker.readAsString() == _execRepairVersion;
    } catch (_) {
      return false;
    }
  }

  /// Ensures rootfs + loader look launchable (repairs older installs in place).
  ///
  /// Serialized against install/uninstall.
  Future<void> ensureLaunchReady() => _serialize(_ensureLaunchReady);

  Future<void> _ensureLaunchReady() async {
    if (_root == null || nativeLibraryDir == null) await refresh();
    if (!hasNativeProot) {
      throw StateError('Bundled proot runtime missing. Reinstall Nabby.');
    }
    if (!await Directory('${rootfsDir.path}/etc').exists()) {
      throw StateError('Ubuntu rootfs missing. Install from Linux env setup.');
    }
    final loader = prootLoader;
    if (!await loader.exists()) {
      throw StateError('Bundled proot loader missing (libproot-loader.so).');
    }
    await fixRootfsExecBits();
    await Directory('${root.path}/tmp').create(recursive: true);
    await Directory('${root.path}/l2s').create(recursive: true);
    if (_killOnExitSupported == null && await prootBin.exists()) {
      _killOnExitSupported = await _probeKillOnExit();
    }
  }

  /// proot rejects `--kill-on-exit` when its build predates it, so probe the
  /// bundled binary once per service instance.
  Future<bool> _probeKillOnExit() async {
    Process? proc;
    try {
      proc = await Process.start(prootBin.path, ['--help']);
      final output = await Future.wait([
        proc.stdout.transform(utf8.decoder).join(),
        proc.stderr.transform(utf8.decoder).join(),
      ]).timeout(const Duration(seconds: 5));
      final code = await proc.exitCode.timeout(const Duration(seconds: 2));
      return code == 0 && output.join().contains('kill-on-exit');
    } catch (_) {
      try {
        proc?.kill(ProcessSignal.sigkill);
      } catch (_) {}
      return false;
    }
  }

  /// Removes the embedded Ubuntu environment (keeps SSH data and the
  /// downloaded tarball cache untouched).
  ///
  /// Serialized against [install]; only reports [LinuxEnvStatus.missing]
  /// once the deletes succeeded.
  Future<void> uninstall() => _serialize(_uninstall);

  Future<void> _uninstall() async {
    if (_root == null) await refresh();
    final root = _root;
    if (root == null) return;
    _uninstallInFlight = true;
    try {
      final targets = <FileSystemEntity>[
        Directory('${root.path}/rootfs'),
        markerFile,
        _execRepairMarker,
        Directory('${root.path}/tmp'),
        Directory('${root.path}/l2s'),
      ];
      Object? failure;
      StackTrace? failureStack;
      for (final target in targets) {
        try {
          if (await target.exists()) await target.delete(recursive: true);
        } catch (e, st) {
          failure ??= e;
          failureStack ??= st;
        }
      }
      if (failure != null) {
        error = _friendlyError(failure);
        status = await Directory('${rootfsDir.path}/etc').exists()
            ? LinuxEnvStatus.ready
            : LinuxEnvStatus.failed;
        notifyListeners();
        Error.throwWithStackTrace(
          failure,
          failureStack ?? StackTrace.current,
        );
      }
      status = LinuxEnvStatus.missing;
      error = null;
      progress = 0;
      progressLabel = '';
      _resetSteps();
      notifyListeners();
    } finally {
      _uninstallInFlight = false;
    }
  }

  /// Argv for an interactive Ubuntu login — equivalent to
  /// `proot-distro login ubuntu`.
  List<String> loginArgv() {
    final rootfs = rootfsDir.path;
    // Avoid `/usr/bin/env` as the first guest program when possible; bash is
    // enough. Guest env is set via `--change-id`/`-0` + exported host vars
    // that proot passes through carefully — we set them in the bash -lc.
    final argv = <String>[
      prootBin.path,
      '--link2symlink',
      if (_killOnExitSupported == true) '--kill-on-exit',
      '-0',
      '-r',
      rootfs,
      '-b',
      '/dev',
      '-b',
      '/proc',
      '-b',
      '/sys',
    ];
    if (Directory('/sdcard').existsSync()) {
      argv.addAll(['-b', '/sdcard:/sdcard']);
    }
    argv.addAll([
      '-w',
      '/root',
      '/bin/bash',
      '-lc',
      // Do not leak host-only paths into the guest.
      'unset TMPDIR LD_LIBRARY_PATH PROOT_TMP_DIR PROOT_L2S_DIR '
          'PROOT_LOADER PROOT_LOADER_32; '
          'export TMPDIR=/tmp HOME=/root USER=root LOGNAME=root '
          'TERM=xterm-256color LANG=C.UTF-8 '
          'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; '
          'cd /root; exec /bin/bash -l',
    ]);
    return argv;
  }

  /// Host-side env for launching bundled proot (Android W^X safe).
  Map<String, String> prootHostEnv() {
    final lib = nativeLibraryDir ?? '';
    final loader = '$lib/libproot-loader.so';
    final loader32 = File('$lib/libproot-loader32.so').existsSync()
        ? '$lib/libproot-loader32.so'
        : loader;
    return {
      'PROOT_TMP_DIR': '${root.path}/tmp',
      'PROOT_L2S_DIR': '${root.path}/l2s',
      // Termux proot: getenv("PROOT_LOADER") ?: hardcoded termux path
      'PROOT_LOADER': loader,
      'PROOT_LOADER_32': loader32,
      'LD_LIBRARY_PATH': lib,
      'HOME': homeDir.path,
      'TMPDIR': '${root.path}/tmp',
    };
  }

  /// Synthetic profile used for the Linux env terminal tab.
  static SshProfile profile() => SshProfile(
        id: 'linux-env-ubuntu',
        name: 'Linux env',
        host: 'ubuntu',
        user: 'root',
        color: 0xFFE95420,
        term: 'xterm-256color',
      );

  static SshProfile localShellProfile() => SshProfile(
        id: 'local-shell',
        name: 'Local Terminal',
        host: 'local',
        user: Platform.isAndroid ? 'android' : Platform.localHostname,
        color: 0xFF5BC0BE,
        term: 'xterm-256color',
      );
}

class _InstallCancelled implements Exception {
  const _InstallCancelled();

  @override
  String toString() => 'Install cancelled';
}
