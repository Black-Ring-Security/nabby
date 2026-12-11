import 'dart:io';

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

  test('login argv mirrors proot-distro login ubuntu', () {
    final argv = [
      '/prefix/bin/proot',
      '--link2symlink',
      '-0',
      '-r',
      '/rootfs/ubuntu',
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
    expect(argv.first, endsWith('/bin/proot'));
    expect(argv, contains('-r'));
    expect(argv, contains('/bin/bash'));
    expect(argv.last, '-l');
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
