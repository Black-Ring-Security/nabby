import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/keys.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:nabby/services/tabby_import.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('quick connect parsing', () {
    final a = SshProfile.parseQuick('nero@10.0.0.5:2222')!;
    expect([a.user, a.host, a.port], ['nero', '10.0.0.5', 2222]);
    final b = SshProfile.parseQuick('example.com')!;
    expect([b.user, b.host, b.port], ['root', 'example.com', 22]);
    final c = SshProfile.parseQuick('me@[::1]:22')!;
    expect([c.user, c.host, c.port], ['me', '::1', 22]);
    expect(SshProfile.parseQuick('  '), isNull);
  });

  test('profile json roundtrip', () {
    final p = SshProfile(
      host: 'h',
      user: 'u',
      name: 'Host',
      group: 'G',
      port: 2222,
      color: 0xFF112233,
      colorScheme: 'Tabby Default',
      isFavorite: true,
      lastUsed: DateTime.parse('2026-01-02T03:04:05.000Z'),
      forwards: [
        PortForward(
          type: ForwardType.dynamic,
          host: '127.0.0.1',
          port: 1080,
          targetAddress: '10.0.0.2',
          targetPort: 80,
          description: 'socks',
        ),
      ],
    );
    final q = SshProfile.fromJson(p.toJson());
    expect(q.toJson(), p.toJson());
    expect(q.forwards.single.type, ForwardType.dynamic);
    expect(q.forwards.single.targetPort, 80);
    expect(q.forwards.single.host, '127.0.0.1');
  });

  test('tabby config import', () {
    const yaml = '''
version: 8
groups:
  - id: g1
    name: Work
profiles:
  - type: local
    name: shell
  - type: ssh
    name: Bastion
    id: ssh:custom:bastion
    options:
      host: bastion.example.com
      user: admin
  - type: ssh
    name: Internal
    group: g1
    options:
      host: 10.1.1.1
      port: 2200
      user: deploy
      auth: publicKey
      jumpHost: ssh:custom:bastion
      forwardedPorts:
        - type: Local
          host: 127.0.0.1
          port: 8080
          targetAddress: 127.0.0.1
          targetPort: 80
''';
    final list = TabbyImport.parse(yaml);
    expect(list.length, 2);
    final internal = list[1];
    expect(internal.group, 'Work');
    expect(internal.port, 2200);
    expect(internal.auth, AuthType.auto);
    expect(internal.jumpHostId, list[0].id);
    expect(internal.forwards.single.targetPort, 80);
  });

  test('tabby import resolves nested groups and warns about missing jump hosts', () {
    const yaml = '''
groups:
  - id: g1
    name: Work
  - id: g2
    name: Prod
    parentGroupId: g1
profiles:
  - type: ssh
    name: Box
    group: g2
    options:
      host: 10.0.0.1
      user: deploy
      jumpHost: ssh:missing
''';
    final list = TabbyImport.parse(yaml);
    expect(list.single.group, 'Work/Prod');
    expect(list.single.jumpHostId, isNull);
    expect(TabbyImport.lastWarnings, isNotEmpty);
  });

  test('ed25519 key generation roundtrip', () {
    final k = KeyTools.generateEd25519('test@nabby');
    expect(k.publicLine, startsWith('ssh-ed25519 '));
    expect(
      KeyTools.validate(k.pem),
      k.publicLine.replaceFirst(' test@nabby', ''),
    );
    final enc = KeyTools.generateEd25519('x', passphrase: 'secret');
    expect(KeyTools.isEncrypted(enc.pem), isTrue);
    expect(
      () => KeyTools.validate(enc.pem, passphrase: 'wrong'),
      throwsA(anything),
    );
    expect(
      KeyTools.validate(enc.pem, passphrase: 'secret'),
      startsWith('ssh-ed25519 '),
    );
  });

  test('sftp tab is reused per host and remembers its folder', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    final settings = AppSettings(prefs);
    final manager = SessionManager(store, settings);
    final profile = SshProfile(host: 'example.com', user: 'me');

    final first = manager.openSftp(profile);
    expect(first.state, SessionState.connecting);
    expect(manager.sessions, [first]);

    first.rememberPath('/var/log');
    final second = manager.openSftp(profile);
    expect(second, same(first));
    expect(manager.sessions.length, 1);
    expect(second.path, '/var/log');

    await store.saveProfile(profile);
    await store.rememberSftpPath(profile, '/srv/app');
    expect(store.sftpPathFor(profile), '/srv/app');

    await manager.closeSession(first);
    expect(manager.sessions, isEmpty);
  });
}
