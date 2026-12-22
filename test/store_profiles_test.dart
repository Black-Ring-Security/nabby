import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late Store store;
  late SshProfile host;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = Store(prefs);
    host = SshProfile(name: 'Web', host: 'example.test', user: 'demo');
    await store.saveProfile(host, password: 'old');
    await store.rememberSftpPath(host, '/srv/web');
  });

  test('renaming a host retains its password and last folder', () async {
    final renamed = host.copy()..name = 'Web server';
    await store.saveProfile(renamed);
    store.touchProfile(host);
    expect(await store.connectionPassword(renamed), 'old');
    expect(store.sftpPathFor(renamed), '/srv/web');
    final fromDisk = Store(prefs).profiles.single;
    expect(fromDisk.name, 'Web server');
    expect(fromDisk.lastUsed, isNotNull);
    expect(prefs.getString('profiles'), isNot(contains('old')));
  });

  test(
    'edits isolate account data even during a late connection callback',
    () async {
      final other = host.copy()..user = 'another';
      await Future.wait([
        store.saveProfile(other, password: 'new'),
        store.savePassword(host, 'stale'),
        store.rememberSftpPath(host, '/wrong'),
      ]);
      store.touchProfile(host);
      expect(await store.connectionPassword(host), isNull);
      expect(await store.connectionPassword(other), 'new');
      expect(store.sftpPathFor(other), isNull);
      expect(other.lastUsed, isNull);
      await store.rememberSftpPath(other, '/srv/new');
      expect(store.sftpPathFor(host), isNull);
      expect(store.sftpPathFor(other), '/srv/new');
      final moved = other.copy()..port = 2200;
      await store.saveProfile(moved);
      expect(await store.passwordFor(host.id), isNull);
      expect(store.sftpPathFor(moved), isNull);
    },
  );

  test('a delayed passphrase prompt cannot replace or restore a key', () async {
    final key = StoredKey(name: 'Work');
    await store.saveKey(key, pem: 'original');
    await store.rememberKeyPassphrase(key.id, 'original', 'first');
    expect(await store.keyPassphrase(key.id), 'first');
    await store.saveKey(key, pem: 'replacement');
    await store.rememberKeyPassphrase(key.id, 'original', 'late');
    expect(await store.keyPassphrase(key.id), isNull);
    await store.deleteKey(key);
    await store.rememberKeyPassphrase(key.id, 'replacement', 'late');
    expect(await store.keyPassphrase(key.id), isNull);
    expect(await store.keyPem(key.id), isNull);
    expect(Store(prefs).keys, isEmpty);
  });

  test('a deleted profile cannot be recreated by background tasks', () async {
    await store.deleteProfile(host);
    await store.savePassword(host, 'stale');
    await store.rememberSftpPath(host, '/srv/web');
    store.touchProfile(host);
    expect(await store.passwordFor(host.id), isNull);
    expect(prefs.containsKey('sftpPath:${host.id}'), isFalse);
    expect(Store(prefs).profiles, isEmpty);
  });

  test('an old transfer never displaces an open tab at the new address', () {
    final manager = SessionManager(store, AppSettings(prefs));
    addTearDown(manager.dispose);
    final old = manager.openSftp(host)..setTransferring(true);
    final moved = host.copy()..host = 'other.test';
    final current = manager.openSftp(moved);
    expect(manager.sessions, [old, current]);
    old.setTransferring(false);
    expect(manager.openSftp(moved), same(current));
    expect(manager.sessions, [old, current]);
  });
}
