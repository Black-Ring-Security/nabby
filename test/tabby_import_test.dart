import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/tabby_import.dart';

void main() {
  test('imports remote, dynamic and local port forwards', () {
    const yaml = '''
profiles:
  - type: ssh
    name: Forwards
    options:
      host: 10.0.0.5
      forwardedPorts:
        - type: Remote
          host: 0.0.0.0
          port: 9000
          targetAddress: 10.0.0.9
          targetPort: 3000
          description: web
        - type: Dynamic
          port: 1080
        - type: Local
          host: 127.0.0.1
          port: 8080
          targetPort: 80
''';
    final p = TabbyImport.parse(yaml).single;
    expect(p.forwards.map((f) => f.type).toList(), [
      ForwardType.remote,
      ForwardType.dynamic,
      ForwardType.local,
    ]);
    expect(p.forwards[0].host, '0.0.0.0');
    expect(p.forwards[0].port, 9000);
    expect(p.forwards[0].targetAddress, '10.0.0.9');
    expect(p.forwards[0].targetPort, 3000);
    expect(p.forwards[0].description, 'web');
    // Missing fields fall back to loopback defaults.
    expect(p.forwards[1].host, '127.0.0.1');
    expect(p.forwards[1].port, 1080);
    expect(p.forwards[1].targetAddress, '127.0.0.1');
    expect(p.forwards[1].targetPort, 0);
  });

  test('maps password and keyboard-interactive auth', () {
    const yaml = '''
profiles:
  - type: ssh
    name: Password
    options:
      host: a
      auth: password
  - type: ssh
    name: Keyboard
    options:
      host: b
      auth: keyboardInteractive
  - type: ssh
    name: Default
    options:
      host: c
  - type: ssh
    name: Key
    options:
      host: d
      auth: publicKey
''';
    final list = TabbyImport.parse(yaml);
    expect(list.map((p) => p.auth).toList(), [
      AuthType.password,
      AuthType.keyboardInteractive,
      AuthType.auto,
      AuthType.auto,
    ]);
    expect(TabbyImport.lastWarnings.single, contains('key login'));
  });

  test('resolves a jump host defined after its user', () {
    const yaml = '''
profiles:
  - type: ssh
    name: Front
    id: ssh:front
    options:
      host: front
      jumpHost: ssh:bastion
  - type: ssh
    name: Bastion
    id: ssh:bastion
    options:
      host: bastion
''';
    final list = TabbyImport.parse(yaml);
    expect(list[0].jumpHostId, isNotNull);
    expect(list[0].jumpHostId, list[1].id);
    expect(TabbyImport.lastWarnings, isEmpty);
  });

  test('warns once about unresolved jump hosts', () {
    const yaml = '''
profiles:
  - type: ssh
    name: A
    options:
      host: a
      jumpHost: ssh:gone
  - type: ssh
    name: B
    options:
      host: b
      jumpHost: ssh:also-gone
  - type: ssh
    name: C
    options:
      host: c
''';
    final list = TabbyImport.parse(yaml);
    expect(list.map((p) => p.jumpHostId).toList(), everyElement(isNull));
    expect(TabbyImport.lastWarnings.single, contains('2 jump host(s)'));
  });

  test('warnings do not leak between imports', () {
    TabbyImport.parse('''
profiles:
  - type: ssh
    options:
      host: a
      jumpHost: missing
''');
    expect(TabbyImport.lastWarnings, isNotEmpty);

    TabbyImport.parse('''
profiles:
  - type: ssh
    options:
      host: b
''');
    expect(TabbyImport.lastWarnings, isEmpty);
  });

  test('converts keepalive and ready timeouts to seconds', () {
    const yaml = '''
profiles:
  - type: ssh
    options:
      host: a
      keepaliveInterval: 45000
      readyTimeout: 5000
  - type: ssh
    options:
      host: b
''';
    final list = TabbyImport.parse(yaml);
    expect(list[0].keepaliveInterval, 45);
    expect(list[0].readyTimeout, 5);
    expect(list[1].keepaliveInterval, 30);
    expect(list[1].readyTimeout, 20);
  });

  test('joins startup scripts that send without expecting', () {
    const yaml = '''
profiles:
  - type: ssh
    options:
      host: a
      scripts:
        - send: whoami
        - send: cd /tmp
          expect: prompt
        - send: uptime
''';
    expect(TabbyImport.parse(yaml).single.startupCommand, 'whoami\nuptime');
  });

  test('ignores non-ssh profiles and ssh profiles without a host', () {
    const yaml = '''
profiles:
  - type: local
    name: shell
  - type: ssh
    name: no host
    options:
      user: someone
  - type: ssh
    name: ok
    options:
      host: h
''';
    final list = TabbyImport.parse(yaml);
    expect(list.single.host, 'h');
    expect(list.single.user, 'root');
  });

  test('rejects yaml that is not a tabby config', () {
    expect(
      () => TabbyImport.parse('- just\n- a list\n'),
      throwsA(isA<FormatException>()),
    );
    expect(TabbyImport.lastWarnings, isEmpty);
  });
}
