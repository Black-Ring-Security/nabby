import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile.dart';

/// Host metadata is already saved. Only writing the password failed.
class CredentialSaveFailure implements Exception {
  const CredentialSaveFailure();
}

typedef ImportKeyMaterial = ({StoredKey key, String pem, String? passphrase});

/// Persists profiles, keys and known hosts. Secrets go to the Android Keystore
/// backed secure storage; everything else to shared preferences.
class Store extends ChangeNotifier {
  Store(this._prefs) {
    _load();
  }

  final SharedPreferences _prefs;
  static const _secure = FlutterSecureStorage();

  /// Bump when the on-disk shape changes so [_load] can migrate old data.
  /// v3: known hosts are grouped per host key type.
  static const _schemaVersion = 3;
  static const _schemaKey = 'schemaVersion';

  final List<SshProfile> profiles = [];
  final List<StoredKey> keys = [];
  int _profilesRevision = 0;

  /// Changes only when saved host data changes. UI search results can use this
  /// instead of rebuilding their index for unrelated session or key updates.
  int get profilesRevision => _profilesRevision;

  void _profilesChanged() {
    _profilesRevision++;
    notifyListeners();
  }

  /// `host:port` -> {normalized key type: `SHA256:fingerprint`}.
  /// A server can offer several host keys (ed25519, rsa, ecdsa), so each type
  /// is stored separately instead of one value that flips on algorithm changes.
  final Map<String, Map<String, String>> knownHosts = {};

  /// `rsa-sha2-256/512` and `ssh-rsa` all describe the same RSA host key.
  static String normalizeHostKeyType(String type) =>
      type.startsWith('rsa-sha2-') ? 'ssh-rsa' : type;

  String? knownHostFor(String hostPort, String type) =>
      knownHosts[hostPort]?[normalizeHostKeyType(type)];

  /// Serializes mutations so concurrent saves/deletes cannot interleave and
  /// resurrect entries or orphan secrets.
  Future<void> _mutations = Future.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _mutations.then((_) => action());
    _mutations = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  void _load() {
    final version = _prefs.getInt(_schemaKey) ?? 1;

    _loadProfiles();
    _loadKeys();
    _loadKnownHosts();

    final changed = _normalizeProfiles();
    if (version < _schemaVersion || changed) {
      if (profiles.isNotEmpty || changed) _bestEffort(_writeProfiles());
      _prefs.setInt(_schemaKey, _schemaVersion);
    }
  }

  List<dynamic>? _decodeList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } catch (_) {
      // Fall through to quarantine.
    }
    _quarantine(key, raw);
    // The raw value is preserved under the quarantine key; reset the main key
    // so the same data isn't quarantined again on every launch.
    _prefs.setString(key, '[]');
    return null;
  }

  void _loadProfiles() {
    final entries = _decodeList('profiles');
    if (entries == null) return;
    var changed = false;
    for (final e in entries) {
      try {
        final map = Map<String, dynamic>.from(e as Map);
        final p = SshProfile.fromJson(map);
        profiles.add(p);
        // Rewrite normalized entries (clamped ports, regenerated ids, ...) so
        // the next launch sees the same id and values.
        if (jsonEncode(p.toJson()) != jsonEncode(map)) changed = true;
      } catch (_) {
        _quarantine('profiles', e);
        changed = true;
      }
    }
    if (changed) _bestEffort(_writeProfiles());
  }

  void _loadKeys() {
    final entries = _decodeList('keys');
    if (entries == null) return;
    var changed = false;
    for (final e in entries) {
      try {
        final map = Map<String, dynamic>.from(e as Map);
        final k = StoredKey.fromJson(map);
        keys.add(k);
        if (jsonEncode(k.toJson()) != jsonEncode(map)) changed = true;
      } catch (_) {
        _quarantine('keys', e);
        changed = true;
      }
    }
    if (changed) _bestEffort(_writeKeys());
  }

  void _loadKnownHosts() {
    final raw = _prefs.getString('knownHosts');
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Not an object');
      final valid = <String, Map<String, String>>{};
      for (final e in decoded.entries) {
        if (e.key is! String) continue;
        final hostPort = e.key as String;
        final value = e.value;
        if (value is String) {
          // v2 format: one "type SHA256:..." value per host.
          final space = value.indexOf(' ');
          if (space > 0) {
            valid[hostPort] = {
              normalizeHostKeyType(value.substring(0, space)): value.substring(
                space + 1,
              ),
            };
          }
        } else if (value is Map) {
          final types = <String, String>{};
          value.forEach((t, fp) {
            if (t is String && fp is String && fp.isNotEmpty) {
              types[normalizeHostKeyType(t)] = fp;
            }
          });
          if (types.isNotEmpty) valid[hostPort] = types;
        }
      }
      knownHosts.addAll(valid);
    } catch (_) {
      // Never let corrupt host keys take the app down at startup.
      _quarantine('knownHosts', raw);
      knownHosts.clear();
      _prefs.setString('knownHosts', '{}');
    }
  }

  /// Keeps unparsable raw data recoverable instead of silently dropping it.
  void _quarantine(String key, Object? raw) {
    final qKey = '$key.corrupt';
    final entry = raw is String ? raw : jsonEncode(raw);
    final prior = _prefs.getString(qKey);
    if (prior == null) {
      _prefs.setString(qKey, entry);
      return;
    }
    final existing = <dynamic>[];
    try {
      final decoded = jsonDecode(prior);
      if (decoded is List) {
        existing.addAll(decoded);
      } else {
        existing.add(prior);
      }
    } catch (_) {
      existing.add(prior);
    }
    existing.add(entry);
    _prefs.setString(qKey, jsonEncode(existing));
  }

  /// Clears self-referencing, dangling and cyclic jump hosts. Returns whether
  /// anything changed.
  bool _normalizeProfiles() {
    final ids = profiles.map((p) => p.id).toSet();
    var changed = false;
    for (final p in profiles) {
      if (p.jumpHostId != null &&
          (p.jumpHostId == p.id || !ids.contains(p.jumpHostId))) {
        p.jumpHostId = null;
        changed = true;
      }
    }
    for (final p in profiles) {
      final seen = <String>{};
      var cur = p;
      while (cur.jumpHostId != null) {
        if (!seen.add(cur.id)) {
          cur.jumpHostId = null;
          changed = true;
          break;
        }
        final next = profileById(cur.jumpHostId);
        if (next == null) {
          cur.jumpHostId = null;
          changed = true;
          break;
        }
        cur = next;
      }
    }
    return changed;
  }

  static void _bestEffort(Future<void> operation) {
    unawaited(
      operation.catchError((Object _) {
        debugPrint('Could not persist a nonessential store update');
      }),
    );
  }

  /// SharedPreferences updates its cache before the platform write returns.
  /// Reload after a rejected write so the next read cannot report success.
  Future<void> _persist(String key, Object value) async {
    try {
      if (!await _prefs.setString(key, jsonEncode(value))) {
        throw StateError('Storage write refused');
      }
    } catch (_) {
      try {
        await _prefs.reload();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _writeProfiles([List<SshProfile>? next]) =>
      _persist('profiles', (next ?? profiles).map((p) => p.toJson()).toList());

  Future<void> _writeKeys([List<StoredKey>? next]) =>
      _persist('keys', (next ?? keys).map((k) => k.toJson()).toList());

  Future<void> _commitKnownHosts(Map<String, Map<String, String>> next) async {
    await _persist('knownHosts', next);
    knownHosts
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  SshProfile? profileById(String? id) =>
      id == null ? null : profiles.where((p) => p.id == id).firstOrNull;

  StoredKey? keyById(String? id) =>
      id == null ? null : keys.where((k) => k.id == id).firstOrNull;

  List<String> get groups {
    final g = profiles
        .map((p) => p.group)
        .where((g) => g.isNotEmpty)
        .toSet()
        .toList();
    g.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return g;
  }

  /// Persist an approved import as one list. Never move an existing password
  /// to another endpoint, even if a profile changed after the preview.
  Future<void> mergeProfiles(List<SshProfile> incoming) =>
      _serialized(() async {
        final merged = {for (final p in profiles) p.id: p};
        for (final p in incoming) {
          final previous = merged[p.id];
          if (previous != null && !previous.sameEndpoint(p)) {
            throw StateError('Saved host changed');
          }
          merged[p.id] = p;
        }
        await _writeProfiles(merged.values.toList());
        profiles
          ..clear()
          ..addAll(merged.values);
        _profilesChanged();
      });

  Future<void> mergeKnownHosts(
    Map<String, Map<String, String>> incoming, {
    required bool replace,
  }) => _serialized(() async {
    final merged = {
      for (final e in knownHosts.entries) e.key: {...e.value},
    };
    for (final host in incoming.entries) {
      final local = merged[host.key] ??= {};
      for (final entry in host.value.entries) {
        if (replace || !local.containsKey(entry.key)) {
          local[entry.key] = entry.value;
        }
      }
    }
    await _commitKnownHosts(merged);
  });

  Future<void> saveProfile(SshProfile p, {String? password}) {
    return _serialized(() async {
      // Never persist a self-reference or a jump-host cycle. Dangling ids are
      // kept here because imports may save the target later.
      if (p.jumpHostId != null) {
        final seen = <String>{p.id};
        var cur = profileById(p.jumpHostId);
        while (cur != null) {
          if (!seen.add(cur.id)) {
            p.jumpHostId = null;
            break;
          }
          cur = profileById(cur.jumpHostId);
        }
      }
      final i = profiles.indexWhere((e) => e.id == p.id);
      final moved = i >= 0 && !profiles[i].sameEndpoint(p);
      if (moved) {
        // A profile ID survives edits and restores. Its old password and
        // last folder must never follow it to a different account or server.
        await _secure.delete(key: 'pw:${p.id}');
        await _prefs.remove('sftpPath:${p.id}');
        p.lastUsed = null;
      }
      final next = [...profiles];
      if (i >= 0) {
        next[i] = p;
      } else {
        next.add(p);
      }
      await _writeProfiles(next);
      profiles
        ..clear()
        ..addAll(next);
      // A failed secure write must be reported separately so the editor can
      // keep the user's draft without suggesting the host was lost.
      try {
        if (password != null) {
          if (password.isEmpty && !moved) {
            await _secure.delete(key: 'pw:${p.id}');
          } else if (password.isNotEmpty) {
            await _secure.write(key: 'pw:${p.id}', value: password);
          }
        }
      } catch (_) {
        throw const CredentialSaveFailure();
      } finally {
        _profilesChanged();
      }
    });
  }

  void touchProfile(SshProfile p) {
    _bestEffort(
      _serialized(() async {
        final saved = profileById(p.id);
        if (saved == null || !saved.sameEndpoint(p)) return;
        saved.lastUsed = DateTime.now();
        await _writeProfiles();
        _profilesChanged();
      }),
    );
  }

  Future<void> deleteProfile(SshProfile p) {
    return _serialized(() async {
      final next = [
        for (final other in profiles)
          if (other.id != p.id)
            if (other.jumpHostId == p.id)
              (other.copy()..jumpHostId = null)
            else
              other,
      ];
      await _writeProfiles(next);
      // If secure storage is unavailable keep the entry visible for retry.
      try {
        await _prefs.remove('sftpPath:${p.id}');
        await _secure.delete(key: 'pw:${p.id}');
      } catch (_) {
        await _writeProfiles();
        rethrow;
      }
      profiles
        ..clear()
        ..addAll(next);
      _profilesChanged();
    });
  }

  Future<String?> passwordFor(String profileId) =>
      _secure.read(key: 'pw:$profileId');

  // An open tab can outlive edits or deletion of its saved host. Serialize
  // the check with edits so an old tab cannot read or replace a new secret.
  Future<String?> connectionPassword(SshProfile p) => _serialized(() async {
    if (profileById(p.id)?.sameEndpoint(p) != true) return null;
    return passwordFor(p.id);
  });

  Future<void> savePassword(SshProfile p, String password) {
    return _serialized(() async {
      if (profileById(p.id)?.sameEndpoint(p) != true) return;
      await _secure.write(key: 'pw:${p.id}', value: password);
    });
  }

  Future<void> saveKey(
    StoredKey k, {
    required String pem,
    String? passphrase,
    bool keepPassphrase = false,
  }) {
    return _serialized(() async {
      final i = keys.indexWhere((e) => e.id == k.id);
      final next = [...keys];
      if (i >= 0) {
        next[i] = k;
      } else {
        next.add(k);
      }
      final oldPem = i < 0 ? null : await keyPem(k.id);
      final oldPass = i < 0 ? null : await keyPassphrase(k.id);
      await _secure.write(key: 'key:${k.id}', value: pem);
      try {
        if (passphrase != null && passphrase.isNotEmpty) {
          await _secure.write(key: 'kp:${k.id}', value: passphrase);
        } else if (!keepPassphrase) {
          await _secure.delete(key: 'kp:${k.id}');
        }
        await _writeKeys(next);
      } catch (_) {
        // Do not leave a key with no visible metadata after a failed import.
        await _secure.write(key: 'key:${k.id}', value: oldPem);
        await _secure.write(key: 'kp:${k.id}', value: oldPass);
        rethrow;
      }
      keys
        ..clear()
        ..addAll(next);
      notifyListeners();
    });
  }

  Future<void> renameKey(StoredKey k, String name) {
    return _serialized(() async {
      final index = keys.indexWhere((e) => e.id == k.id);
      if (index < 0) return;
      final next = [...keys];
      next[index] = StoredKey.fromJson(keys[index].toJson())..name = name;
      await _writeKeys(next);
      keys[index] = next[index];
      notifyListeners();
    });
  }

  Future<String?> keyPem(String keyId) => _secure.read(key: 'key:$keyId');

  Future<String?> keyPassphrase(String keyId) => _secure.read(key: 'kp:$keyId');

  /// Remembering a passphrase must never re-import a removed key or overwrite
  /// the metadata of a key that was renamed while the dialog was open.
  Future<void> rememberKeyPassphrase(
    String id,
    String pem,
    String passphrase,
  ) => _serialized(() async {
    if (keyById(id) == null || await keyPem(id) != pem) return;
    await _secure.write(key: 'kp:$id', value: passphrase);
  });

  Future<void> deleteKey(StoredKey k) {
    return _serialized(() async {
      final remaining = keys.where((e) => e.id != k.id).toList();
      final unlinked = [
        for (final p in profiles)
          if (p.keyId == k.id) (p.copy()..keyId = null) else p,
      ];
      await _writeProfiles(unlinked);
      try {
        await _writeKeys(remaining);
        try {
          // Remove the private material only once both metadata writes
          // succeeded. A failed write must leave the key usable.
          await _secure.delete(key: 'kp:${k.id}');
          await _secure.delete(key: 'key:${k.id}');
        } catch (_) {
          await _writeKeys();
          rethrow;
        }
      } catch (_) {
        await _writeProfiles();
        rethrow;
      }
      keys
        ..clear()
        ..addAll(remaining);
      profiles
        ..clear()
        ..addAll(unlinked);
      _profilesChanged();
    });
  }

  Future<void> setKnownHost(String hostPort, String type, String fingerprint) =>
      mergeKnownHosts({
        hostPort: {normalizeHostKeyType(type): fingerprint},
      }, replace: true);

  Future<void> removeKnownHost(String hostPort, {String? type}) =>
      _serialized(() async {
        final next = {
          for (final e in knownHosts.entries) e.key: {...e.value},
        };
        if (type == null) {
          next.remove(hostPort);
        } else {
          final entry = next[hostPort];
          entry?.remove(normalizeHostKeyType(type));
          if (entry != null && entry.isEmpty) next.remove(hostPort);
        }
        await _commitKnownHosts(next);
      });

  /// Applies an approved restore as one recoverable storage operation. Every
  /// metadata and secure-storage write is rolled back if a later write fails.
  Future<void> applyImport({
    required List<SshProfile> incomingProfiles,
    required List<ImportKeyMaterial> incomingKeys,
    required Map<String, Map<String, String>> incomingKnownHosts,
    required bool replaceKnownHosts,
  }) => _serialized(() async {
    if (incomingProfiles.isEmpty &&
        incomingKeys.isEmpty &&
        incomingKnownHosts.isEmpty) {
      return;
    }
    final snapshot = await _captureSnapshot();
    try {
      final mergedProfiles = {for (final p in profiles) p.id: p};
      for (final profile in incomingProfiles) {
        final existing = mergedProfiles[profile.id];
        if (existing != null && !existing.sameEndpoint(profile)) {
          throw StateError('Saved host changed');
        }
        mergedProfiles[profile.id] = profile;
      }

      final mergedKeys = [...keys];
      for (final item in incomingKeys) {
        if (mergedKeys.any((key) => key.id == item.key.id)) {
          throw StateError('Key already exists');
        }
        await _secure.write(key: 'key:${item.key.id}', value: item.pem);
        if (item.passphrase != null && item.passphrase!.isNotEmpty) {
          await _secure.write(
            key: 'kp:${item.key.id}',
            value: item.passphrase!,
          );
        }
        mergedKeys.add(item.key);
      }

      final mergedKnownHosts = {
        for (final entry in knownHosts.entries) entry.key: {...entry.value},
      };
      for (final entry in incomingKnownHosts.entries) {
        final local = mergedKnownHosts[entry.key] ??= {};
        for (final key in entry.value.entries) {
          if (replaceKnownHosts || !local.containsKey(key.key)) {
            local[key.key] = key.value;
          }
        }
      }

      await _persist(
        'profiles',
        mergedProfiles.values.map((p) => p.toJson()).toList(),
      );
      await _persist('keys', mergedKeys.map((key) => key.toJson()).toList());
      if (incomingKnownHosts.isNotEmpty) {
        await _persist('knownHosts', mergedKnownHosts);
      }

      profiles
        ..clear()
        ..addAll(mergedProfiles.values);
      keys
        ..clear()
        ..addAll(mergedKeys);
      if (incomingKnownHosts.isNotEmpty) {
        knownHosts
          ..clear()
          ..addAll(mergedKnownHosts);
      }
      _profilesRevision++;
      notifyListeners();
    } catch (error, stack) {
      try {
        await _restoreSnapshot(
          snapshot,
          extraKeyIds: incomingKeys.map((item) => item.key.id),
        );
      } catch (rollbackError) {
        debugPrint('Import rollback failed: $rollbackError');
      }
      Error.throwWithStackTrace(error, stack);
    }
  });

  Future<_StoreSnapshot> _captureSnapshot() async {
    final secrets = <String, ({String? pem, String? passphrase})>{};
    for (final key in keys) {
      secrets[key.id] = (
        pem: await keyPem(key.id),
        passphrase: await keyPassphrase(key.id),
      );
    }
    return _StoreSnapshot(
      profiles: profiles.map((profile) => profile.copy()).toList(),
      keys: keys.map((key) => StoredKey.fromJson(key.toJson())).toList(),
      knownHosts: {
        for (final entry in knownHosts.entries) entry.key: {...entry.value},
      },
      secrets: secrets,
    );
  }

  Future<void> _restoreSnapshot(
    _StoreSnapshot snapshot, {
    Iterable<String> extraKeyIds = const [],
  }) async {
    final currentIds = {...keys.map((key) => key.id), ...extraKeyIds};
    final savedIds = snapshot.keys.map((key) => key.id).toSet();
    for (final id in currentIds.difference(savedIds)) {
      await _secure.delete(key: 'key:$id');
      await _secure.delete(key: 'kp:$id');
    }
    for (final entry in snapshot.secrets.entries) {
      if (entry.value.pem == null) {
        await _secure.delete(key: 'key:${entry.key}');
      } else {
        await _secure.write(key: 'key:${entry.key}', value: entry.value.pem!);
      }
      if (entry.value.passphrase == null) {
        await _secure.delete(key: 'kp:${entry.key}');
      } else {
        await _secure.write(
          key: 'kp:${entry.key}',
          value: entry.value.passphrase!,
        );
      }
    }
    await _persist(
      'profiles',
      snapshot.profiles.map((profile) => profile.toJson()).toList(),
    );
    await _persist('keys', snapshot.keys.map((key) => key.toJson()).toList());
    await _persist('knownHosts', snapshot.knownHosts);
    profiles
      ..clear()
      ..addAll(snapshot.profiles.map((profile) => profile.copy()));
    keys
      ..clear()
      ..addAll(snapshot.keys.map((key) => StoredKey.fromJson(key.toJson())));
    knownHosts
      ..clear()
      ..addAll({
        for (final entry in snapshot.knownHosts.entries)
          entry.key: {...entry.value},
      });
    _profilesRevision++;
    notifyListeners();
  }

  /// Last folder visited in SFTP for a host, so reopening picks up where you left.
  String? sftpPathFor(SshProfile profile) =>
      profileById(profile.id)?.sameEndpoint(profile) == true
      ? _prefs.getString('sftpPath:${profile.id}')
      : null;

  Future<void> rememberSftpPath(SshProfile profile, String path) =>
      _serialized(() async {
        if (profileById(profile.id)?.sameEndpoint(profile) != true) return;
        try {
          final ok = await _prefs.setString('sftpPath:${profile.id}', path);
          if (!ok) debugPrint('Failed to persist SFTP path');
        } catch (_) {
          // A cache failure must not fail an otherwise successful listing.
          debugPrint('Failed to persist SFTP path');
        }
      });
}

class _StoreSnapshot {
  _StoreSnapshot({
    required this.profiles,
    required this.keys,
    required this.knownHosts,
    required this.secrets,
  });

  final List<SshProfile> profiles;
  final List<StoredKey> keys;
  final Map<String, Map<String, String>> knownHosts;
  final Map<String, ({String? pem, String? passphrase})> secrets;
}
