import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/deb_extract.dart';
import 'package:nabby/services/linux_env.dart';

void main() {
  test('synthetic local and linux env profiles', () {
    final local = LinuxEnvService.localShellProfile();
    expect(local.id, 'local-shell');
    expect(local.displayName, 'Local Terminal');

    final linux = LinuxEnvService.profile();
    expect(linux.id, 'linux-env-ubuntu');
    expect(linux.displayName, 'Linux env');
    expect(linux.color, 0xFFE95420);
  });

  test('login argv uses bundled proot and bash -lc', () {
    final home = Directory.systemTemp.createTempSync('nabby-argv-');
    addTearDown(() => home.deleteSync(recursive: true));
    final env = LinuxEnvService()..debugSetHomeForTest(home);
    env.nativeLibraryDir = '/data/app/app/lib/arm64';
    final argv = env.loginArgv();
    expect(argv.first, endsWith('libproot.so'));
    expect(argv, contains('-r'));
    expect(argv, contains('/bin/bash'));
    expect(argv, contains('-lc'));
    expect(argv.last, contains('exec /bin/bash -l'));
    final host = env.prootHostEnv();
    expect(host['PROOT_LOADER'], endsWith('libproot-loader.so'));
    expect(host['PROOT_LOADER_32'], isNotNull);
  });

  test('displayPath rewrites app home as \$HOME', () {
    final env = LinuxEnvService();
    // Simulate refresh() home assignment via private field through install path:
    // use a temp dir and the public API after setting via mirror of refresh layout.
    final home = Directory.systemTemp.createTempSync('nabby-home-');
    addTearDown(() => home.deleteSync(recursive: true));
    // ignore: invalid_use_of_visible_for_testing_member
    env.debugSetHomeForTest(home);
    final linux = '${home.path}/linux/cache/ubuntu.tar.xz';
    expect(env.displayPath(linux), '\$HOME/linux/cache/ubuntu.tar.xz');
    expect(env.displayPath(home.path), '\$HOME');
    expect(env.displayPath('/other/path'), '/other/path');
  });

  test('fixRootfsExecBits marks guest binaries executable', () async {
    final home = Directory.systemTemp.createTempSync('nabby-exec-');
    addTearDown(() => home.deleteSync(recursive: true));
    final env = LinuxEnvService()..debugSetHomeForTest(home);
    final bin = Directory('${env.rootfsDir.path}/usr/bin')
      ..createSync(recursive: true);
    final guest = File('${bin.path}/env')..writeAsStringSync('#!/bin/sh\n');
    // Strip execute bit if present.
    Process.runSync('chmod', ['644', guest.path]);
    expect(guest.statSync().mode & 0x41, 0); // no owner/other exec roughly
    await env.fixRootfsExecBits();
    final mode = guest.statSync().mode;
    expect(mode & 0x40, isNonZero, reason: 'owner execute bit should be set');
  });

  test('extractFileToDisk unpacks tar.xz without busybox', () async {
    final work = Directory.systemTemp.createTempSync('nabby-tar-');
    addTearDown(() => work.deleteSync(recursive: true));
    final rootfs = Directory('${work.path}/payload/etc')..createSync(recursive: true);
    File('${rootfs.path}/os-release').writeAsStringSync('NAME=Ubuntu\n');
    final tarPath = '${work.path}/ubuntu.tar.xz';
    final packed = await Process.run('tar', [
      '-cJf',
      tarPath,
      '-C',
      work.path,
      'payload',
    ]);
    expect(packed.exitCode, 0, reason: '${packed.stderr}');

    final out = Directory('${work.path}/out')..createSync();
    await extractFileToDisk(tarPath, out.path, throwOnError: true);
    expect(File('${out.path}/payload/etc/os-release').existsSync(), isTrue);
  });

  test('deb extract pulls Termux usr files into prefix', () async {
    final debPath = '/tmp/debtest/libtalloc.deb';
    if (!File(debPath).existsSync()) {
      return;
    }
    final out = await Directory.systemTemp.createTemp('nabby-prefix-');
    addTearDown(() => out.delete(recursive: true));
    final written = await DebExtract.extractToPrefix(File(debPath), out);
    expect(written, isNotEmpty);
    expect(
      written.any((p) => p.contains('lib') && p.contains('talloc')),
      isTrue,
      reason: 'expected libtalloc shared library, got $written',
    );
  });
}
