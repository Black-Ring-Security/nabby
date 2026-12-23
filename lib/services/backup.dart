import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../models/profile.dart';
import 'backup_keys.dart';
import 'settings.dart';
import 'store.dart';
import 'ssh_import.dart';
import 'tabby_import.dart';

typedef KeyEntry = ({StoredKey key, String pem, String? passphrase});

/// A decoded document contains no references to the live store. All file
/// parsing and private-key encryption run outside the UI isolate.
class BackupDocument {
  BackupDocument({
    required this.profiles,
    this.hostKeys = const {},
    this.settings,
    this.encryptedKeys,
    this.unresolvedJumps = 0,
    this.keyLogins = 0,
    this.importSource = 'nabby',
    this.importWarnings = const [],
  });

  final List<SshProfile> profiles;
  final Map<String, Map<String, String>> hostKeys;
  final Map<String, dynamic>? settings;
  final Map<String, dynamic>? encryptedKeys;
  final int unresolvedJumps;
  final int keyLogins;
  final String importSource;
  final List<String> importWarnings;

  static Future<BackupDocument> read(Uint8List bytes, {bool tabby = false}) =>
      Isolate.run(() {
        final text = utf8.decode(bytes);
        if (tabby) {
          return BackupDocument(
            profiles: TabbyImport.parse(text),
            unresolvedJumps: TabbyImport.unresolvedJumps,
            keyLogins: TabbyImport.keyLogins,
          );
        }
        final json = jsonDecode(text);
        if (json is! Map<String, dynamic>) throw const FormatException();
        return BackupDocument.fromJson(json);
      });

  /// Detects Nabby, Tabby, OpenSSH, common JSON/CSV exports, and SSH address
  /// lists without importing passwords or private keys.
  static Future<BackupDocument> readAuto(Uint8List bytes, {String? fileName}) =>
      Isolate.run(() {
        final text = utf8.decode(bytes);
        final value = text.trimLeft();
        if (value.startsWith('{') || value.startsWith('[')) {
          final decoded = jsonDecode(text);
          if (decoded is Map<String, dynamic> && decoded['app'] == 'nabby') {
            return BackupDocument.fromJson(decoded);
          }
        }
        final result = SshImport.parse(text, fileName: fileName);
        return BackupDocument(
          profiles: result.profiles,
          unresolvedJumps: result.unresolvedJumps,
          keyLogins: result.keyLogins,
          importSource: result.source.name,
          importWarnings: result.warnings,
        );
      });

  factory BackupDocument.fromJson(Map<String, dynamic> data) {
    final version = data['version'] ?? 1;
    if (data['app'] != 'nabby' || (version != 1 && version != 2)) {
      throw const FormatException('Unsupported backup');
    }
    final encrypted = data['keysEncrypted'];
    final settings = data['settings'];
    final hosts = data['profiles'];
    if ((version == 2 && encrypted == null) ||
        (encrypted != null && encrypted is! Map<String, dynamic>) ||
        (settings != null && settings is! Map<String, dynamic>) ||
        hosts is! List) {
      throw const FormatException('Incomplete backup');
    }
    final profiles = <SshProfile>[];
    for (final raw in hosts) {
      if (raw is! Map<String, dynamic>) throw const FormatException();
      profiles.add(SshProfile.fromJson(raw));
    }
    final known = <String, Map<String, String>>{};
    void add(String host, String type, String fingerprint) {
      if (host.trim().isEmpty ||
          type.trim().isEmpty ||
          fingerprint.trim().isEmpty) {
        throw const FormatException('Invalid host key');
      }
      (known[host] ??= {})[Store.normalizeHostKeyType(type)] = fingerprint;
    }

    final typed = data['knownHostsByType'];
    if (typed is Map<String, dynamic>) {
      for (final host in typed.entries) {
        final keys = host.value as Map<String, dynamic>;
        for (final key in keys.entries) {
          add(host.key, key.key, key.value as String);
        }
      }
    } else {
      // v1 stored a single "algorithm fingerprint" string per host.
      final old = data['knownHosts'] as Map<String, dynamic>? ?? {};
      for (final entry in old.entries) {
        final value = entry.value as String;
        final space = value.indexOf(' ');
        if (space < 1) throw const FormatException('Invalid host key');
        add(entry.key, value.substring(0, space), value.substring(space + 1));
      }
    }
    return BackupDocument(
      profiles: profiles,
      hostKeys: known,
      settings: settings,
      encryptedKeys: encrypted,
    );
  }

  Future<List<KeyEntry>> unlock(String passphrase) {
    final blob = encryptedKeys;
    if (blob == null) return Future.value([]);
    return Isolate.run(() {
      final payload = BackupKeys.decrypt(blob, passphrase);
      final entries = <KeyEntry>[];
      for (final item in payload['keys'] as List) {
        final key = StoredKey.fromJson(item['meta'] as Map<String, dynamic>);
        final pem = item['pem'] as String;
        if (pem.trim().isEmpty || key.publicKey.trim().isEmpty) {
          throw const FormatException('Incomplete private key');
        }
        entries.add((
          key: key,
          pem: pem,
          passphrase: item['passphrase'] as String?,
        ));
      }
      return entries;
    });
  }

  static Future<Uint8List> export(
    Store store,
    AppSettings settings, {
    String? passphrase,
  }) async {
    final data = <String, dynamic>{
      'app': 'nabby',
      'version': passphrase == null ? 1 : 2,
      'profiles': store.profiles.map((p) => p.toJson()).toList(),
      'knownHosts': {
        for (final e in store.knownHosts.entries)
          if (e.value.isNotEmpty)
            e.key: '${e.value.keys.first} ${e.value.values.first}',
      },
      'knownHostsByType': {
        for (final e in store.knownHosts.entries) e.key: {...e.value},
      },
      'settings': settings.toJson(),
    };
    final keys = <Map<String, dynamic>>[];
    if (passphrase != null) {
      for (final k in store.keys.toList()) {
        final pem = await store.keyPem(k.id);
        // A partial key backup must not be reported as successful.
        if (pem == null || pem.isEmpty) throw StateError('Missing key');
        keys.add({
          'meta': k.toJson(),
          'pem': pem,
          'passphrase': await store.keyPassphrase(k.id),
        });
      }
    }
    return _encode(data, keys, passphrase);
  }

  static Future<Uint8List> _encode(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> keys,
    String? passphrase,
  ) => Isolate.run(() {
    if (passphrase != null) {
      data['keysEncrypted'] = BackupKeys.encrypt({'keys': keys}, passphrase);
    }
    return utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
  });
}
