import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/host_search.dart';
import 'package:nabby/models/profile.dart';

void main() {
  final app = SshProfile(
    name: 'Web one',
    host: 'www.example.net',
    user: 'Admin',
    group: 'Work',
    port: 2222,
  );
  final db = SshProfile(
    name: 'Web two',
    host: 'db.example.net',
    user: 'dev',
    jumpHostId: app.id,
  );
  final other = SshProfile(host: app.host, user: 'deploy', port: app.port);

  test('an ambiguous search has no default connection', () {
    for (final text in ['weB', 'example', 'www.example.net:2222']) {
      final result = HostSearch([db, app, other], text);
      expect(result.matches.length, greaterThan(1));
      expect(result.saved, isNull);
      expect(result.quick, isNull);
    }
    expect(HostSearch([app, app.copy()], app.address).saved, isNull);
    expect(HostSearch([app], '').saved, isNull);
  });

  test('exact host name takes precedence over a match on its jump host', () {
    final result = HostSearch([db, app], 'Web One');
    expect(result.matches, containsAll([app, db]));
    expect(result.saved, app);
    expect(HostSearch([db, app], 'Work').saved, app);
    expect(HostSearch([db, app], 'www.example.net:2222').saved, app);
  });

  test('only an exact endpoint reuses a saved connection for an address', () {
    final profiles = [db, app, other];
    expect(
      HostSearch(profiles, 'ssh://Admin@WWW.example.net:2222/').saved,
      app,
    );
    expect(HostSearch(profiles, 'deploy@www.example.net:2222').saved, other);
    final changed = HostSearch(profiles, 'admin@www.example.net:2222');
    expect(changed.saved, isNull);
    expect(changed.quick?.user, 'admin');
    expect(HostSearch(profiles, 'Admin@www.example.net').quick?.port, 22);
  });

  test('invalid pasted input cannot become a saved host', () {
    for (final text in [
      'ssh://user:password@example.net',
      'https://example.net',
      'admin@host/home',
      'ssh://',
      'ssh user@host',
      '@host',
      'a:b:c',
      '[wrong]',
      'user@',
      'user@host:65536',
      'host:0',
      'a host',
      'host?key=value',
      'host\u0000',
      'user@host\u202E.net',
      'host#fragment',
    ]) {
      expect(SshProfile.parseQuick(text), isNull, reason: text);
    }
  });

  test('IPv6 addresses and SSH aliases round-trip through the address', () {
    for (final text in ['me@[::1]:2222', 'dev@lab_1', 'root@[2001:db8::2]']) {
      expect(SshProfile.parseQuick(text)!.address, text);
    }
    expect(SshProfile.parseQuick('::1')!.host, '::1');
    expect(SshProfile.normalizeHost('[2001:db8::1]'), '2001:db8::1');
    expect(SshProfile.normalizeHost('box:22'), isNull);
  });
}
