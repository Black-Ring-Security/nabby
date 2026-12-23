import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/backup.dart';
import 'package:nabby/services/import_file.dart';
import 'package:nabby/services/keys.dart';
import 'package:nabby/services/restore_plan.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/store.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/restore_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late Store store;
  late AppSettings settings;
  late SshProfile existing;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = Store(prefs);
    settings = AppSettings(prefs);
    existing = SshProfile(name: 'Gateway', host: 'jump.test', user: 'demo');
    await store.saveProfile(existing, password: 'profile-credential');
  });

  test(
    'plain and encrypted backups round-trip without saved account passwords',
    () async {
      final generated = KeyTools.generateEd25519('backup');
      final key = StoredKey(name: 'Work', publicKey: generated.publicLine);
      await store.saveKey(key, pem: generated.pem);
      await store.setKnownHost('jump.test:22', 'ssh-ed25519', 'SHA256:sample');
      await store.setKnownHost('jump.test:22', 'rsa-sha2-256', 'SHA256:other');
      await settings.update((s) => s.showHiddenFiles = true);
      final plain = await BackupDocument.export(store, settings);
      final encrypted = await BackupDocument.export(
        store,
        settings,
        passphrase: 'a temporary phrase',
      );
      for (final bytes in [plain, encrypted]) {
        expect(utf8.decode(bytes), isNot(contains('profile-credential')));
        expect(utf8.decode(bytes), isNot(contains('PRIVATE KEY')));
        final document = await BackupDocument.read(bytes);
        expect(document.profiles.single.address, existing.address);
        expect(document.hostKeys, store.knownHosts);
        expect(document.settings?['showHiddenFiles'], isTrue);
      }
      expect((await BackupDocument.read(plain)).encryptedKeys, isNull);
      final restored = await BackupDocument.read(encrypted);
      expect(
        (await restored.unlock('a temporary phrase')).single.pem,
        generated.pem,
      );
      await expectLater(restored.unlock('another phrase'), throwsA(anything));
      final detected = await BackupDocument.readAuto(
        encrypted,
        fileName: 'backup.json',
      );
      expect(detected.importSource, 'nabby');
      expect(detected.profiles.single.address, existing.address);
      expect(detected.encryptedKeys, isNotNull);
      expect(store.profiles, [existing]);
    },
  );

  test('legacy host keys are normalized and unsupported backups rejected', () {
    final old = BackupDocument.fromJson({
      'app': 'nabby',
      'profiles': [],
      'knownHosts': {'db.test:22': 'rsa-sha2-512 SHA256:old'},
    });
    expect(old.hostKeys['db.test:22'], {'ssh-rsa': 'SHA256:old'});
    for (final invalid in [
      {'app': 'other', 'profiles': []},
      {'app': 'nabby', 'version': 3, 'profiles': []},
      {'app': 'nabby', 'version': 2, 'profiles': []},
      {
        'app': 'nabby',
        'profiles': ['not a host'],
      },
    ]) {
      expect(() => BackupDocument.fromJson(invalid), throwsFormatException);
    }
  });

  test('providers without a length cannot exceed the import limit', () async {
    final stream = Stream.fromIterable([Uint8List(3), Uint8List(4)]);
    await expectLater(readBounded(stream, 6), throwsA(isA<ImportTooLarge>()));
    expect(await readBounded(Stream.value([0, 1, 2]), 3), [0, 1, 2]);
  });

  test(
    'duplicate keys and jump hosts resolve to the IDs on this device',
    () async {
      final local = StoredKey(name: 'Work', publicKey: 'ssh-ed25519 xyz work');
      await store.saveKey(local, pem: 'local');
      final imported = StoredKey(
        name: 'Import',
        publicKey: 'ssh-ed25519 xyz other',
      );
      final jump = SshProfile.fromJson(existing.toJson()..remove('id'));
      final target = SshProfile(
        name: 'Database',
        host: 'db.test',
        jumpHostId: jump.id,
        keyId: imported.id,
        startupCommand: 'uptime',
        forwards: [PortForward(type: ForwardType.local, port: 9000)],
      );
      final plan = RestorePlan(
        BackupDocument(profiles: [target, jump]),
        store,
        keys: [(key: imported, pem: 'imported', passphrase: null)],
      );
      expect(plan.duplicateKeys, 1);
      expect(plan.duplicateHosts, 1);
      expect(plan.commandCount, 1);
      expect(store.profiles, [existing]);
      expect(target.jumpHostId, jump.id);
      await plan.apply(store, settings, RestoreOptions());
      final reloaded = Store(prefs);
      final db = reloaded.profileById(target.id)!;
      expect(db.jumpHostId, existing.id);
      expect(db.keyId, local.id);
      expect(db.startupCommand, isEmpty);
      expect(db.forwards, isEmpty);
      expect(await store.keyPem(local.id), 'local');
    },
  );

  test('matching IDs cannot move a password to another server', () async {
    final moved = existing.copy()..host = 'other.test';
    final plan = RestorePlan(BackupDocument(profiles: [moved]), store);
    expect(plan.updated, isEmpty);
    expect(plan.added.single.id, isNot(existing.id));
    await plan.apply(store, settings, RestoreOptions()..updateExisting = true);
    expect(store.profiles, hasLength(2));
    expect(await store.connectionPassword(plan.added.single), isNull);
    expect(await store.connectionPassword(existing), 'profile-credential');
  });

  test('conflict choices update only the selected existing hosts', () async {
    final second = SshProfile(name: 'Database', host: 'db.test', user: 'demo');
    await store.saveProfile(second, password: 'db-credential');
    final firstEdit = existing.copy()..name = 'Gateway updated';
    final secondEdit = second.copy()..name = 'Database updated';
    final plan = RestorePlan(
      BackupDocument(profiles: [firstEdit, secondEdit]),
      store,
    );
    expect(plan.updated, hasLength(2));
    final choices = RestoreOptions()..updateProfileIds.add(existing.id);
    await plan.apply(store, settings, choices);
    expect(store.profileById(existing.id)?.name, 'Gateway updated');
    expect(store.profileById(second.id)?.name, 'Database');
    expect(await store.connectionPassword(second), 'db-credential');
  });

  test(
    'profiles, settings, commands, and host key trust have separate opt-ins',
    () async {
      final edit = existing.copy()
        ..name = 'New name'
        ..startupCommand = 'pwd';
      await store.setKnownHost('jump.test:22', 'ssh-ed25519', 'SHA256:local');
      final document = BackupDocument(
        profiles: [edit],
        settings: {'fontSize': 18},
        hostKeys: {
          'jump.test:22': {
            'ssh-ed25519': 'SHA256:changed',
            'ssh-rsa': 'SHA256:new',
          },
        },
      );
      final plan = RestorePlan(document, store);
      final choices = RestoreOptions()
        ..includeSettings = false
        ..includeHostKeys = true;
      await plan.apply(store, settings, choices);
      expect(store.profileById(existing.id)?.name, 'Gateway');
      expect(settings.fontSize, 13);
      expect(store.knownHostFor('jump.test:22', 'ssh-ed25519'), 'SHA256:local');
      expect(store.knownHostFor('jump.test:22', 'ssh-rsa'), 'SHA256:new');
      await plan.apply(
        store,
        settings,
        RestoreOptions()
          ..updateExisting = true
          ..includeCommands = true
          ..replaceHostKeys = true,
      );
      final updated = Store(prefs);
      expect(updated.profileById(existing.id)?.name, 'New name');
      expect(updated.profileById(existing.id)?.startupCommand, 'pwd');
      expect(
        updated.knownHostFor('jump.test:22', 'ssh-ed25519'),
        'SHA256:changed',
      );
      expect(AppSettings(prefs).fontSize, 18);
    },
  );

  test('invalid jumps fail before any material is written', () async {
    final first = SshProfile(host: 'one.test');
    final second = SshProfile(host: 'two.test', jumpHostId: first.id);
    first.jumpHostId = second.id;
    final key = StoredKey(name: 'Import', publicKey: 'ssh-ed25519 xyz work');
    final plan = RestorePlan(
      BackupDocument(profiles: [first, second]),
      store,
      keys: [(key: key, pem: 'imported', passphrase: null)],
    );
    await expectLater(
      plan.apply(store, settings, RestoreOptions()),
      throwsFormatException,
    );
    expect(store.profiles, [existing]);
    expect(store.keys, isEmpty);
    expect(await store.keyPem(key.id), isNull);
  });

  testWidgets(
    'reviewing and cancelling a restore never modifies stored hosts',
    (tester) async {
      final current = await pumpNabby(tester, size: const Size(320, 568));
      final plan = RestorePlan(
        BackupDocument(
          profiles: [SshProfile(host: 'web.test', startupCommand: 'uptime')],
          settings: {'fontSize': 22},
          hostKeys: {
            'web.test:22': {'ssh-ed25519': 'SHA256:example'},
          },
        ),
        current,
      );
      final result = reviewImport(
        navigatorKey.currentState!.overlay!.context,
        plan,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('New hosts (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uptime'), findsOneWidget);
      expect(
        tester.widgetList<Checkbox>(find.byType(Checkbox)).map((w) => w.value),
        [true, false, false],
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(current.profiles, isEmpty);
    },
  );
}
