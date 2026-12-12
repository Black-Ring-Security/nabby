import 'dart:convert';
import 'dart:io';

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

  Future<void> refresh() async {
    status = LinuxEnvStatus.checking;
    error = null;
    notifyListeners();
    try {
      _home = await getApplicationSupportDirectory();
      _root = Directory('${_home!.path}/linux');
      abi = await _detectAbi();
      nativeLibraryDir = await _nativeLibDir();
      _resetSteps();
      await _markCachedSteps();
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
      status = LinuxEnvStatus.failed;
      error = _friendlyError(e);
    }
    notifyListeners();
  }

  Future<String?> _nativeLibDir() async {
    try {
      return await _channel.invokeMethod<String>('getNativeLibraryDir');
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
    if (await tarball.exists()) {
      final expected = _rootfsSha256[arch];
      if (expected != null && await _fileSha256(tarball) == expected) {
        _setStep('ubuntu-download', LinuxInstallStepState.done);
      }
    }
    if (await Directory('${rootfsDir.path}/etc').exists()) {
      _setStep('ubuntu-extract', LinuxInstallStepState.done);
    }
  }

  Future<String> _detectAbi() async {
    try {
      final v = await _channel.invokeMethod<String>('getAbi');
      if (v != null && _rootfsUrls.containsKey(v)) return v;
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
  Future<void> install({http.Client? client}) async {
    final httpClient = client ?? http.Client();
    status = LinuxEnvStatus.installing;
    error = null;
    progress = 0;
    progressLabel = 'Preparing…';
    notifyListeners();
    try {
      await refresh();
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
      _setStep('ubuntu-download', LinuxInstallStepState.done);

      progressLabel = 'Extracting Ubuntu…';
      progress = 0.85;
      _setStep('ubuntu-extract', LinuxInstallStepState.running);
      notifyListeners();
      await _extractRootfs(tarball);
      _setStep('ubuntu-extract', LinuxInstallStepState.done);

      await markerFile.writeAsString(
        jsonEncode({
          'distro': 'ubuntu',
          'codename': _ubuntuCodename,
          'abi': arch,
          'prootDistro': _prootDistroVersion,
          'proot': 'jniLibs/libproot.so',
          'home': '\$HOME/linux',
          'installedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );

      progress = 1;
      progressLabel = 'Ready';
      status = LinuxEnvStatus.ready;
      notifyListeners();
    } catch (e) {
      status = LinuxEnvStatus.failed;
      error = _friendlyError(e);
      progressLabel = 'Failed';
      for (final s in steps) {
        if (s.state == LinuxInstallStepState.running) {
          s.state = LinuxInstallStepState.failed;
        }
      }
      notifyListeners();
      rethrow;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<String> _fileSha256(File file) async {
    final digest = AccumulatorSink<Digest>();
    final hash = sha256.startChunkedConversion(digest);
    await for (final chunk in file.openRead()) {
      hash.add(chunk);
    }
    hash.close();
    return digest.events.single.toString();
  }

  /// Downloads [url] to [dest], skipping when checksum matches and resuming
  /// partial `.partial` files via HTTP Range when the server allows it.
  Future<void> _downloadFile(
    String url,
    File dest, {
    String? expectedSha256,
    required http.Client client,
    void Function(double progress)? onProgress,
  }) async {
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
    final res = await client.send(req);

    var append = false;
    if (res.statusCode == 206) {
      append = existing > 0;
    } else if (res.statusCode == 200) {
      existing = 0;
      append = false;
      if (await partial.exists()) await partial.delete();
    } else if (res.statusCode == 416 && existing > 0) {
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
      await for (final chunk in res.stream) {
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
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// Extracts Ubuntu with the Dart `archive` package (no native busybox tar).
  Future<void> _extractRootfs(File tarball) async {
    if (await rootfsDir.exists()) {
      await rootfsDir.delete(recursive: true);
    }
    await rootfsDir.create(recursive: true);

    final staging = Directory('${root.path}/rootfs/_extract');
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);

    try {
      await extractFileToDisk(
        tarball.path,
        staging.path,
        throwOnError: true,
      );
    } catch (e) {
      throw StateError(
        'Extract failed for ${displayPath(tarball.path)}: ${_friendlyError(e)}',
      );
    }

    Directory source = staging;
    if (!await Directory('${staging.path}/etc').exists()) {
      final kids = staging.listSync().whereType<Directory>().toList();
      if (kids.length == 1 &&
          await Directory('${kids.first.path}/etc').exists()) {
        source = kids.first;
      }
    }

    if (await rootfsDir.exists()) await rootfsDir.delete(recursive: true);
    await source.rename(rootfsDir.path);
    if (await staging.exists()) {
      try {
        await staging.delete(recursive: true);
      } catch (_) {}
    }

    if (!await Directory('${rootfsDir.path}/etc').exists()) {
      throw StateError(
        'Ubuntu rootfs looks incomplete (no /etc). Try reinstalling.',
      );
    }

    // Dart/archive extract often drops +x; proot then errors:
    // "'/usr/bin/env' is not executable".
    await fixRootfsExecBits();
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
      await _channel.invokeMethod('chmodTree', {'path': path});
      return;
    } catch (_) {}
    final dir = Directory(path);
    if (!await dir.exists()) return;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) await _chmodX(entity.path);
    }
  }

  /// Restore execute bits on guest binaries (safe to call on every launch).
  Future<void> fixRootfsExecBits() async {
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
    for (final rel in dirs) {
      final d = Directory('${rootfsDir.path}/$rel');
      if (await d.exists()) await _chmodTree(d.path);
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
  }

  /// Ensures rootfs + loader look launchable (repairs older installs in place).
  Future<void> ensureLaunchReady() async {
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
    // Always re-apply +x — cheap and fixes previous broken extracts.
    await fixRootfsExecBits();
    await Directory('${root.path}/tmp').create(recursive: true);
    await Directory('${root.path}/l2s').create(recursive: true);
  }

  /// Removes the embedded Ubuntu environment (keeps SSH data untouched).
  Future<void> uninstall() async {
    if (_root == null) await refresh();
    if (_root != null && await _root!.exists()) {
      await _root!.delete(recursive: true);
    }
    status = LinuxEnvStatus.missing;
    error = null;
    progress = 0;
    progressLabel = '';
    _resetSteps();
    notifyListeners();
  }

  /// Argv for an interactive Ubuntu login — equivalent to
  /// `proot-distro login ubuntu`.
  List<String> loginArgv() {
    final rootfs = rootfsDir.path;
    // Avoid `/usr/bin/env` as the first guest program when possible; bash is
    // enough. Guest env is set via `--change-id`/`-0` + exported host vars
    // that proot passes through carefully — we set them in the bash -lc.
    return [
      prootBin.path,
      '--link2symlink',
      '-0',
      '-r',
      rootfs,
      '-b',
      '/dev',
      '-b',
      '/proc',
      '-b',
      '/sys',
      '-b',
      '/sdcard:/sdcard',
      '-w',
      '/root',
      '/bin/bash',
      '-lc',
      'export HOME=/root USER=root TERM=xterm-256color LANG=C.UTF-8 '
          'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; '
          'cd /root; exec /bin/bash -l',
    ];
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
