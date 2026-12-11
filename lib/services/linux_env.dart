import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/profile.dart';
import 'deb_extract.dart';

/// Status of the embedded Ubuntu (proot-distro style) environment.
enum LinuxEnvStatus { checking, missing, installing, ready, failed }

/// Manages Nabby's embedded Ubuntu rootfs + proot under app-private storage.
///
/// Layout (mirrors Termux proot-distro):
/// ```
/// <files>/linux/
///   prefix/bin/proot
///   prefix/bin/busybox
///   prefix/lib/…
///   rootfs/ubuntu/   # extracted Ubuntu noble
///   cache/           # downloaded debs + tarballs
/// ```
class LinuxEnvService extends ChangeNotifier {
  LinuxEnvService();

  static const _channel = MethodChannel('nabby/linux_env');
  static const _prootDistroVersion = 'v4.18.0';
  static const _ubuntuCodename = 'noble';
  static const _termuxPool = 'https://packages.termux.dev/apt/termux-main';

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

  /// Termux package filenames per ABI (resolved at install time if needed).
  static const _debFilenames = {
    'proot': {
      'aarch64': 'pool/main/p/proot/proot_5.1.107.105_aarch64.deb',
      'arm': 'pool/main/p/proot/proot_5.1.107.105_arm.deb',
      'x86_64': 'pool/main/p/proot/proot_5.1.107.105_x86_64.deb',
    },
    'busybox': {
      'aarch64': 'pool/main/b/busybox/busybox_1.38.0-1_aarch64.deb',
      'arm': 'pool/main/b/busybox/busybox_1.38.0-1_arm.deb',
      'x86_64': 'pool/main/b/busybox/busybox_1.38.0-1_x86_64.deb',
    },
    'libtalloc': {
      'aarch64': 'pool/main/libt/libtalloc/libtalloc_2.5.0_aarch64.deb',
      'arm': 'pool/main/libt/libtalloc/libtalloc_2.5.0_arm.deb',
      'x86_64': 'pool/main/libt/libtalloc/libtalloc_2.5.0_x86_64.deb',
    },
    'libandroid-shmem': {
      'aarch64':
          'pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_aarch64.deb',
      'arm': 'pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_arm.deb',
      'x86_64':
          'pool/main/liba/libandroid-shmem/libandroid-shmem_0.7_x86_64.deb',
    },
  };

  LinuxEnvStatus status = LinuxEnvStatus.checking;
  String? error;
  String progressLabel = '';
  double progress = 0;
  String? abi;
  Directory? _root;

  Directory get root => _root!;
  Directory get prefixDir => Directory('${root.path}/prefix');
  Directory get binDir => Directory('${prefixDir.path}/bin');
  Directory get libDir => Directory('${prefixDir.path}/lib');
  Directory get rootfsDir => Directory('${root.path}/rootfs/ubuntu');
  Directory get cacheDir => Directory('${root.path}/cache');
  File get prootBin => File('${binDir.path}/proot');
  File get busyboxBin => File('${binDir.path}/busybox');
  File get markerFile => File('${root.path}/ubuntu.ready');

  bool get isReady => status == LinuxEnvStatus.ready;

  Future<void> refresh() async {
    status = LinuxEnvStatus.checking;
    error = null;
    notifyListeners();
    try {
      final support = await getApplicationSupportDirectory();
      _root = Directory('${support.path}/linux');
      abi = await _detectAbi();
      if (await markerFile.exists() &&
          await Directory('${rootfsDir.path}/etc').exists() &&
          await prootBin.exists()) {
        status = LinuxEnvStatus.ready;
      } else {
        status = LinuxEnvStatus.missing;
      }
    } catch (e) {
      status = LinuxEnvStatus.failed;
      error = e.toString();
    }
    notifyListeners();
  }

  Future<String> _detectAbi() async {
    try {
      final v = await _channel.invokeMethod<String>('getAbi');
      if (v != null && _rootfsUrls.containsKey(v)) return v;
    } catch (_) {}
    if (Platform.isAndroid) {
      // Last resort guess from environment.
      final abiList = Platform.environment['ANDROID_RUNTIME_ROOT'];
      if (abiList != null) {/* ignore */}
    }
    return 'aarch64';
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

  /// Installs proot stack + Ubuntu rootfs into app storage.
  Future<void> install({http.Client? client}) async {
    final httpClient = client ?? http.Client();
    status = LinuxEnvStatus.installing;
    error = null;
    progress = 0;
    progressLabel = 'Preparing…';
    notifyListeners();
    try {
      await refresh();
      if (_root == null) throw StateError('linux root not initialized');
      final arch = abi ?? await _detectAbi();
      if (!_rootfsUrls.containsKey(arch)) {
        throw StateError('Unsupported CPU architecture: $arch');
      }

      await prefixDir.create(recursive: true);
      await cacheDir.create(recursive: true);
      await rootfsDir.create(recursive: true);
      await Directory('${root.path}/tmp').create(recursive: true);

      // 1) Termux packages → private prefix (proot + libs + busybox)
      final packages = [
        'busybox',
        'libtalloc',
        'libandroid-shmem',
        'proot',
      ];
      for (var i = 0; i < packages.length; i++) {
        final name = packages[i];
        progressLabel = 'Installing $name…';
        progress = 0.05 + (i / packages.length) * 0.25;
        notifyListeners();
        await _installDeb(name, arch, httpClient);
      }

      if (!await prootBin.exists()) {
        throw StateError('proot binary missing after package install');
      }
      await _chmodX(prootBin.path);
      if (await busyboxBin.exists()) await _chmodX(busyboxBin.path);

      // 2) Ubuntu rootfs
      final tarball = File(
        '${cacheDir.path}/ubuntu-$_ubuntuCodename-$arch.tar.xz',
      );
      progressLabel = 'Downloading Ubuntu $_ubuntuCodename…';
      progress = 0.35;
      notifyListeners();
      await _downloadFile(
        _rootfsUrls[arch]!,
        tarball,
        expectedSha256: _rootfsSha256[arch],
        client: httpClient,
        onProgress: (p) {
          progress = 0.35 + p * 0.45;
          notifyListeners();
        },
      );

      progressLabel = 'Extracting Ubuntu…';
      progress = 0.82;
      notifyListeners();
      await _extractRootfs(tarball);

      await markerFile.writeAsString(
        jsonEncode({
          'distro': 'ubuntu',
          'codename': _ubuntuCodename,
          'abi': arch,
          'prootDistro': _prootDistroVersion,
          'installedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );

      progress = 1;
      progressLabel = 'Ready';
      status = LinuxEnvStatus.ready;
      notifyListeners();
    } catch (e) {
      status = LinuxEnvStatus.failed;
      error = e.toString();
      progressLabel = 'Failed';
      notifyListeners();
      rethrow;
    } finally {
      if (client == null) httpClient.close();
    }
  }

  Future<void> _installDeb(
    String name,
    String arch,
    http.Client client,
  ) async {
    final rel = _debFilenames[name]?[arch];
    if (rel == null) throw StateError('No $name package for $arch');
    final url = '$_termuxPool/$rel';
    final deb = File('${cacheDir.path}/$name-$arch.deb');
    await _downloadFile(url, deb, client: client);
    await DebExtract.extractToPrefix(deb, prefixDir);
  }

  Future<void> _downloadFile(
    String url,
    File dest, {
    String? expectedSha256,
    required http.Client client,
    void Function(double progress)? onProgress,
  }) async {
    final req = http.Request('GET', Uri.parse(url));
    final res = await client.send(req);
    if (res.statusCode != 200) {
      throw StateError('Download failed (${res.statusCode}): $url');
    }
    final total = res.contentLength ?? 0;
    final sink = dest.openWrite();
    var received = 0;
    final digest = AccumulatorSink<Digest>();
    final hash = sha256.startChunkedConversion(digest);
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        hash.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();
      hash.close();
      if (expectedSha256 != null) {
        final got = digest.events.single.toString();
        if (got != expectedSha256) {
          await dest.delete();
          throw StateError(
            'Checksum mismatch for ${dest.path}\nexpected $expectedSha256\ngot $got',
          );
        }
      }
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _extractRootfs(File tarball) async {
    if (await rootfsDir.exists()) {
      await rootfsDir.delete(recursive: true);
    }
    await rootfsDir.create(recursive: true);

    ProcessResult result;
    if (await busyboxBin.exists()) {
      result = await Process.run(busyboxBin.path, [
        'tar',
        '-xJf',
        tarball.path,
        '-C',
        rootfsDir.path,
      ], environment: {
        'LD_LIBRARY_PATH': libDir.path,
      });
    } else {
      result = await Process.run('tar', [
        '-xJf',
        tarball.path,
        '-C',
        rootfsDir.path,
      ]);
    }
    if (result.exitCode != 0) {
      final err = '${result.stderr}'.trim();
      throw StateError(
        err.isEmpty ? 'Extract failed (exit ${result.exitCode})' : err,
      );
    }
    if (!await Directory('${rootfsDir.path}/etc').exists()) {
      final kids = rootfsDir.listSync().whereType<Directory>().toList();
      if (kids.length == 1 &&
          await Directory('${kids.first.path}/etc').exists()) {
        final tmp = Directory('${root.path}/rootfs/_flatten');
        if (await tmp.exists()) await tmp.delete(recursive: true);
        await kids.first.rename(tmp.path);
        await rootfsDir.delete(recursive: true);
        await tmp.rename(rootfsDir.path);
      }
    }
    if (!await Directory('${rootfsDir.path}/etc').exists()) {
      throw StateError(
        'Ubuntu rootfs looks incomplete (no /etc). Try reinstalling.',
      );
    }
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
    notifyListeners();
  }

  /// Argv for an interactive Ubuntu login — equivalent to
  /// `proot-distro login ubuntu`.
  List<String> loginArgv() {
    final rootfs = rootfsDir.path;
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
      '/usr/bin/env',
      '-i',
      'HOME=/root',
      'USER=root',
      'TERM=xterm-256color',
      'LANG=C.UTF-8',
      'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
      '/bin/bash',
      '-l',
    ];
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
