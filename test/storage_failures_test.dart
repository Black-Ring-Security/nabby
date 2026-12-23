import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/backup.dart';
import 'package:nabby/services/restore_plan.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Models the legacy plugin's write-through cache and a failed platform save.
class _Preferences implements SharedPreferences {
  final _disk = <String, String>{};
  final _cache = <String, String>{};
  String? reject;
  String? rejectOnce;

  @override
  int? getInt(String key) => key == 'schemaVersion' ? 3 : null;

  @override
  String? getString(String key) => _cache[key];

  @override
  Future<void> reload() async {
    _cache
      ..clear()
      ..addAll(_disk);
  }

  @override
  Future<bool> setString(String key, String value) async {
    _cache[key] = value;
    if (key == reject) return false;
    if (key == rejectOnce) {
      rejectOnce = null;
      return false;
    }
    _disk[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _cache.remove(key);
    _disk.remove(key);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Preferences prefs;
  late Store store;

  setUp(() {
    prefs = _Preferences();
    FlutterSecureStorage.setMockInitialValues({});
    store = Store(prefs);
  });

  test('failed metadata writes never show hosts that were not saved', () async {
    final host = SshProfile(host: 'web.test', name: 'Original');
    await store.saveProfile(host, password: 'first');
    prefs.reject = 'profiles';
    final renamed = host.copy()..name = 'Changed';
    await expectLater(
      store.saveProfile(renamed, password: 'second'),
      throwsStateError,
    );
    expect(store.profiles.single.name, 'Original');
    expect(Store(prefs).profiles.single.name, 'Original');
    expect(await store.connectionPassword(host), 'first');
    prefs.reject = null;
    await store.saveProfile(renamed, password: 'second');
    expect(Store(prefs).profiles.single.name, 'Changed');
    expect(await store.connectionPassword(host), 'second');
  });

  test(
    'failed multi-part imports roll back keys, hosts, and fingerprints',
    () async {
      final key = StoredKey(name: 'Imported');
      final profile = SshProfile(name: 'Imported host', host: 'imported.test');
      prefs.rejectOnce = 'knownHosts';
      await expectLater(
        store.applyImport(
          incomingProfiles: [profile],
          incomingKeys: [
            (key: key, pem: 'imported-pem', passphrase: 'imported-pass'),
          ],
          incomingKnownHosts: {
            'imported.test:22': {'ssh-ed25519': 'SHA256:imported'},
          },
          replaceKnownHosts: false,
        ),
        throwsStateError,
      );
      expect(store.profiles, isEmpty);
      expect(store.keys, isEmpty);
      expect(store.knownHosts, isEmpty);
      expect(await store.keyPem(key.id), isNull);
      expect(await store.keyPassphrase(key.id), isNull);
      expect(Store(prefs).profiles, isEmpty);
      expect(Store(prefs).keys, isEmpty);
      expect(Store(prefs).knownHosts, isEmpty);
    },
  );

  test(
    'failed restore rolls settings back with the storage transaction',
    () async {
      final settings = AppSettings(prefs);
      final plan = RestorePlan(
        BackupDocument(
          profiles: [SshProfile(name: 'Imported', host: 'imported.test')],
          settings: {'fontSize': 28},
          hostKeys: {
            'imported.test:22': {'ssh-ed25519': 'SHA256:imported'},
          },
        ),
        store,
      );
      prefs.rejectOnce = 'knownHosts';
      await expectLater(
        plan.apply(store, settings, RestoreOptions()..includeHostKeys = true),
        throwsStateError,
      );
      expect(settings.fontSize, 13);
      expect(AppSettings(prefs).fontSize, 13);
      expect(store.profiles, isEmpty);
      expect(store.knownHosts, isEmpty);
    },
  );

  test(
    'a failed fingerprint write cannot be silently trusted or forgotten',
    () async {
      await store.setKnownHost('web.test:22', 'ssh-ed25519', 'saved');
      prefs.reject = 'knownHosts';
      await expectLater(
        store.setKnownHost('web.test:22', 'ssh-ed25519', 'different'),
        throwsStateError,
      );
      await expectLater(store.removeKnownHost('web.test:22'), throwsStateError);
      expect(store.knownHostFor('web.test:22', 'ssh-ed25519'), 'saved');
      expect(Store(prefs).knownHosts, store.knownHosts);
    },
  );

  test(
    'failed key creation rolls back the secret and leaves no phantom key',
    () async {
      prefs.reject = 'keys';
      final key = StoredKey(name: 'New');
      await expectLater(
        store.saveKey(key, pem: 'test', passphrase: 'demo'),
        throwsStateError,
      );
      expect(await store.keyPem(key.id), isNull);
      expect(await store.keyPassphrase(key.id), isNull);
      expect(store.keys, isEmpty);
      expect(Store(prefs).keys, isEmpty);
    },
  );

  test(
    'failed key removal preserves its secret and associated profile',
    () async {
      final key = StoredKey(name: 'Work');
      await store.saveKey(key, pem: 'test', passphrase: 'demo');
      await store.saveProfile(SshProfile(host: 'work.test', keyId: key.id));
      prefs.reject = 'keys';
      await expectLater(store.deleteKey(key), throwsStateError);
      expect(store.keys.single.name, 'Work');
      expect(Store(prefs).profiles.single.keyId, key.id);
      expect(await store.keyPem(key.id), 'test');
      expect(await store.keyPassphrase(key.id), 'demo');
      prefs.reject = null;
      await store.deleteKey(key);
      expect(Store(prefs).profiles.single.keyId, isNull);
      expect(await store.keyPem(key.id), isNull);
    },
  );

  test(
    'back-to-back failures restore the last saved settings snapshot',
    () async {
      var errors = 0;
      final settings = AppSettings(prefs, onSaveError: () => errors++);
      await settings.update((s) => s.fontSize = 17);
      prefs.reject = 'settings';
      final writes = [
        settings.update((s) => s.fontSize = 22),
        settings.update((s) => s.cursor = 'bar'),
        settings.update((s) => s.locale = 'ar'),
      ];
      expect(settings.locale, 'ar');
      await Future.wait(writes);
      expect(errors, 1);
      expect(settings.fontSize, 17);
      expect(settings.cursor, 'block');
      expect(settings.locale, 'system');
      expect(AppSettings(prefs).toJson(), settings.toJson());
      prefs.reject = null;
      await settings.update((s) => s.fontSize = 20);
      expect(AppSettings(prefs).fontSize, 20);
    },
  );

  test(
    'failed settings update reverts and restore reports failure to caller',
    () async {
      var errors = 0;
      final settings = AppSettings(prefs, onSaveError: () => errors++);
      await settings.update((s) => s.fontSize = 18);
      prefs.reject = 'settings';
      await settings.update((s) => s.fontSize = 24);
      expect(errors, 1);
      expect(settings.fontSize, 18);
      expect(AppSettings(prefs).fontSize, 18);
      await expectLater(
        settings.applyBackup({'fontSize': 28}),
        throwsStateError,
      );
      expect(settings.fontSize, 18);
      expect(errors, 1);
    },
  );
}
