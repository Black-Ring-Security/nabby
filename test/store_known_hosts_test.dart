import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('migrates legacy known-host values', () async {
    SharedPreferences.setMockInitialValues({
      'knownHosts': jsonEncode({'h:22': 'ssh-ed25519 SHA256:abc'}),
      'schemaVersion': 2,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    expect(store.knownHostFor('h:22', 'ssh-ed25519'), 'SHA256:abc');
  });

  test('stores host keys per type and normalizes rsa names', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    await store.setKnownHost('h:22', 'rsa-sha2-256', 'SHA256:rsa');
    expect(store.knownHostFor('h:22', 'ssh-rsa'), 'SHA256:rsa');
    expect(store.knownHostFor('h:22', 'rsa-sha2-512'), 'SHA256:rsa');
    await store.removeKnownHost('h:22', type: 'ssh-rsa');
    expect(store.knownHosts, isEmpty);
  });

  test('migrates legacy rsa values to the normalized type', () async {
    SharedPreferences.setMockInitialValues({
      'knownHosts': jsonEncode({'h:22': 'rsa-sha2-512 SHA256:rsa'}),
      'schemaVersion': 2,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    expect(store.knownHostFor('h:22', 'ssh-rsa'), 'SHA256:rsa');
    expect(store.knownHostFor('h:22', 'rsa-sha2-256'), 'SHA256:rsa');
  });

  test('drops legacy values without a fingerprint', () async {
    SharedPreferences.setMockInitialValues({
      'knownHosts': jsonEncode({'h:22': 'ssh-ed25519'}),
      'schemaVersion': 2,
    });
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    expect(store.knownHosts, isEmpty);
  });

  test(
    'keeps several key types per host and removes them one by one',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = Store(prefs);
      await store.setKnownHost('h:22', 'ssh-ed25519', 'SHA256:ed');
      await store.setKnownHost('h:22', 'rsa-sha2-256', 'SHA256:rsa');
      await store.setKnownHost('h:22', 'ecdsa-sha2-nistp256', 'SHA256:ec');
      await store.setKnownHost('h:2222', 'ssh-ed25519', 'SHA256:other');

      expect(store.knownHostFor('h:22', 'ssh-ed25519'), 'SHA256:ed');
      expect(store.knownHostFor('h:22', 'ssh-rsa'), 'SHA256:rsa');
      expect(store.knownHostFor('h:22', 'rsa-sha2-512'), 'SHA256:rsa');
      expect(store.knownHostFor('h:22', 'ecdsa-sha2-nistp256'), 'SHA256:ec');
      expect(store.knownHosts['h:22'], hasLength(3));

      await store.removeKnownHost('h:22', type: 'ssh-rsa');
      expect(store.knownHostFor('h:22', 'rsa-sha2-256'), isNull);
      expect(store.knownHostFor('h:22', 'ssh-ed25519'), 'SHA256:ed');
      expect(store.knownHosts['h:22'], hasLength(2));

      await store.removeKnownHost('h:22');
      expect(store.knownHosts.containsKey('h:22'), isFalse);
      expect(store.knownHostFor('h:2222', 'ssh-ed25519'), 'SHA256:other');
    },
  );

  test('persists grouped host keys across restarts', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    await store.setKnownHost('h:22', 'ssh-ed25519', 'SHA256:ed');
    await store.setKnownHost('h:22', 'rsa-sha2-512', 'SHA256:rsa');

    final reloaded = Store(prefs);
    expect(reloaded.knownHostFor('h:22', 'ssh-ed25519'), 'SHA256:ed');
    expect(reloaded.knownHostFor('h:22', 'rsa-sha2-256'), 'SHA256:rsa');
  });

  test('quarantines corrupt known-host json', () async {
    SharedPreferences.setMockInitialValues({'knownHosts': '{not valid json'});
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);

    expect(store.knownHosts, isEmpty);
    expect(prefs.getString('knownHosts'), '{}');
    expect(prefs.getString('knownHosts.corrupt'), '{not valid json');
  });

  test('quarantines a non-object known-host value', () async {
    SharedPreferences.setMockInitialValues({
      'knownHosts': jsonEncode(['h:22']),
    });
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);

    expect(store.knownHosts, isEmpty);
    expect(prefs.getString('knownHosts'), '{}');
    expect(prefs.getString('knownHosts.corrupt'), jsonEncode(['h:22']));
  });

  test('ignores malformed entries inside a valid known-host map', () async {
    SharedPreferences.setMockInitialValues({
      'knownHosts': jsonEncode({
        'good:22': {'ssh-ed25519': 'SHA256:ok'},
        'empty:22': {'ssh-ed25519': ''},
        'junk:22': {'ssh-ed25519': 42},
        'weird:22': 'no-space-here',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final store = Store(prefs);
    expect(store.knownHosts, {
      'good:22': {'ssh-ed25519': 'SHA256:ok'},
    });
  });
}
