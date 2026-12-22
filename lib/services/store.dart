import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile.dart';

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
      if (profiles.isNotEmpty || changed) unawaited(_writeProfiles());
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
    if (changed) unawaited(_writeProfiles());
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
    if (changed) unawaited(_writeKeys());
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
              normalizeHostKeyType(value.substring(0, space)): value.substring(space + 1),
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

  Future<void> _writeProfiles() async {
    final ok = await _prefs.setString(
      'profiles',
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
    if (!ok) debugPrint('Failed to persist profiles');
  }

  Future<void> _writeKeys() async {
    final ok = await _prefs.setString(
      'keys',
      jsonEncode(keys.map((k) => k.toJson()).toList()),
    );
    if (!ok) debugPrint('Failed to persist keys');
  }

  Future<void> _writeKnownHosts() async {
    final ok = await _prefs.setString('knownHosts', jsonEncode(knownHosts));
    if (!ok) debugPrint('Failed to persist known hosts');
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
  Future<void> mergeProfiles(List<SshProfile> incoming) => _serialized(() async {
    final merged = {for (final p in profiles) p.id: p};
    for (final p in incoming) {
      final previous = merged[p.id];
      if (previous != null && !previous.sameEndpoint(p)) {
        throw StateError('Saved host changed');
      }
      merged[p.id] = p;
    }
    final value = jsonEncode(merged.values.map((p) => p.toJson()).toList());
    if (!await _prefs.setString('profiles', value)) {
      throw StateError('Profile import failed');
    }
    profiles
      ..clear()
      ..addAll(merged.values);
    notifyListeners();
  });

  Future<void> mergeKnownHosts(Map<String, Map<String, String>> incoming,
      {required bool replace}) => _serialized(() async {
    final merged = {for (final e in knownHosts.entries) e.key: {...e.value}};
    for (final host in incoming.entries) {
      final local = merged[host.key] ??= {};
      for (final entry in host.value.entries) {
        if (replace || !local.containsKey(entry.key)) {
          local[entry.key] = entry.value;
        }
      }
    }
    if (!await _prefs.setString('knownHosts', jsonEncode(merged))) {
      throw StateError('Host key import failed');
    }
    knownHosts
      ..clear()
      ..addAll(merged);
    notifyListeners();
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
      if (i >= 0) {
        profiles[i] = p;
      } else {
        profiles.add(p);
      }
      // Persist the list before touching secrets so a Keystore failure cannot
      // lose the profile change.
      try {
        await _writeProfiles();
        if (password != null) {
          if (password.isEmpty && !moved) {
            await _secure.delete(key: 'pw:${p.id}');
          } else if (password.isNotEmpty) {
            await _secure.write(key: 'pw:${p.id}', value: password);
          }
        }
      } finally {
        notifyListeners();
      }
    });
  }

  void touchProfile(SshProfile p) {
    final saved = profileById(p.id);
    if (saved == null || !saved.sameEndpoint(p)) return;
    saved.lastUsed = DateTime.now();
    unawaited(_serialized(() async {
      await _writeProfiles();
      notifyListeners();
    }));
  }

  Future<void> deleteProfile(SshProfile p) {
    return _serialized(() async {
      profiles.removeWhere((e) => e.id == p.id);
      for (final o in profiles) {
        if (o.jumpHostId == p.id) o.jumpHostId = null;
      }
      await _prefs.remove('sftpPath:${p.id}');
      await _writeProfiles();
      try {
        await _secure.delete(key: 'pw:${p.id}');
      } catch (e) {
        debugPrint('Could not delete password for ${p.id}: $e');
      } finally {
        notifyListeners();
      }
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
      await _secure.write(key: 'key:${k.id}', value: pem);
      final i = keys.indexWhere((e) => e.id == k.id);
      if (i >= 0) {
        keys[i] = k;
      } else {
        keys.add(k);
      }
      try {
        await _writeKeys();
        if (passphrase != null && passphrase.isNotEmpty) {
          await _secure.write(key: 'kp:${k.id}', value: passphrase);
        } else if (!keepPassphrase) {
          await _secure.delete(key: 'kp:${k.id}');
        }
      } finally {
        notifyListeners();
      }
    });
  }

  Future<void> renameKey(StoredKey k, String name) {
    return _serialized(() async {
      if (!keys.any((e) => e.id == k.id)) return;
      k.name = name;
      await _writeKeys();
      notifyListeners();
    });
  }

  Future<String?> keyPem(String keyId) => _secure.read(key: 'key:$keyId');

  Future<String?> keyPassphrase(String keyId) =>
      _secure.read(key: 'kp:$keyId');

  /// Remembering a passphrase must never re-import a removed key or overwrite
  /// the metadata of a key that was renamed while the dialog was open.
  Future<void> rememberKeyPassphrase(String id, String pem, String passphrase) =>
      _serialized(() async {
        if (keyById(id) == null || await keyPem(id) != pem) return;
        await _secure.write(key: 'kp:$id', value: passphrase);
      });

  Future<void> deleteKey(StoredKey k) {
    return _serialized(() async {
      keys.removeWhere((e) => e.id == k.id);
      for (final p in profiles) {
        if (p.keyId == k.id) p.keyId = null;
      }
      await _writeKeys();
      await _writeProfiles();
      try {
        await _deleteSecrets(['key:${k.id}', 'kp:${k.id}']);
      } finally {
        notifyListeners();
      }
    });
  }

  Future<void> _deleteSecrets(List<String> names) async {
    for (final name in names) {
      try {
        await _secure.delete(key: name);
      } catch (e) {
        debugPrint('Could not delete secret $name: $e');
      }
    }
  }

  Future<void> setKnownHost(String hostPort, String type, String fingerprint) {
    (knownHosts[hostPort] ??= {})[normalizeHostKeyType(type)] = fingerprint;
    notifyListeners();
    return _serialized(_writeKnownHosts);
  }

  Future<void> removeKnownHost(String hostPort, {String? type}) {
    if (type == null) {
      knownHosts.remove(hostPort);
    } else {
      final entry = knownHosts[hostPort];
      entry?.remove(normalizeHostKeyType(type));
      if (entry != null && entry.isEmpty) knownHosts.remove(hostPort);
    }
    notifyListeners();
    return _serialized(_writeKnownHosts);
  }

  /// Last folder visited in SFTP for a host, so reopening picks up where you left.
  String? sftpPathFor(SshProfile profile) =>
      profileById(profile.id)?.sameEndpoint(profile) == true
          ? _prefs.getString('sftpPath:${profile.id}')
          : null;

  Future<void> rememberSftpPath(SshProfile profile, String path) =>
      _serialized(() async {
        if (profileById(profile.id)?.sameEndpoint(profile) != true) return;
        final ok = await _prefs.setString('sftpPath:${profile.id}', path);
        if (!ok) debugPrint('Failed to persist SFTP path');
      });
}
