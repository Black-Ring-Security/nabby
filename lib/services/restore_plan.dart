import 'dart:convert';

import '../models/profile.dart';
import 'backup.dart';
import 'keys.dart';
import 'settings.dart';
import 'store.dart';

class RestoreOptions {
  bool updateExisting = false;
  final Set<String> updateProfileIds = {};
  bool includeCommands = false;
  bool includeHostKeys = false;
  bool replaceHostKeys = false;
  bool includeSettings = true;

  bool updates(SshProfile profile) =>
      updateExisting || updateProfileIds.contains(profile.id);
}

typedef HostKeyEntry = ({String host, String type, String fingerprint});

/// Resolve references before showing a preview or performing any writes.
/// A duplicate key or jump host may have a different ID on this device.
class RestorePlan {
  RestorePlan(this.document, Store store, {List<KeyEntry> keys = const []}) {
    final keyIds = _planKeys(store, keys);
    _planHosts(store, keyIds);
    for (final host in document.hostKeys.entries) {
      for (final key in host.value.entries) {
        final local = store.knownHostFor(host.key, key.key);
        if (local == key.value) continue;
        (local == null ? newHostKeys : changedHostKeys).add((
          host: host.key,
          type: key.key,
          fingerprint: key.value,
        ));
      }
    }
  }

  final BackupDocument document;
  final List<KeyEntry> newKeys = [];
  final List<SshProfile> added = [];
  final List<SshProfile> updated = [];
  final List<HostKeyEntry> newHostKeys = [];
  final List<HostKeyEntry> changedHostKeys = [];
  int duplicateKeys = 0;
  int duplicateHosts = 0;
  int missingKeys = 0;
  int missingJumps = 0;
  int get hostKeyCount => newHostKeys.length + changedHostKeys.length;
  int get commandCount => [...added, ...updated]
      .where((p) => p.startupCommand.trim().isNotEmpty || p.forwards.isNotEmpty)
      .length;

  Map<String, String> _planKeys(Store store, List<KeyEntry> keys) {
    final ids = <String, String>{};
    final local = {
      for (final key in store.keys)
        if (key.publicKey.isNotEmpty)
          KeyTools.publicIdentity(key.publicKey): key.id,
    };
    for (final item in keys) {
      final source = item.key;
      if (ids.containsKey(source.id)) {
        throw const FormatException('Duplicate key ID');
      }
      final identity = KeyTools.publicIdentity(source.publicKey);
      final match = local[identity];
      if (match != null) {
        ids[source.id] = match;
        duplicateKeys++;
        continue;
      }
      final key = store.keyById(source.id) == null
          ? source
          : StoredKey(
              name: source.name,
              type: source.type,
              publicKey: source.publicKey,
            );
      ids[source.id] = key.id;
      local[identity] = key.id;
      newKeys.add((key: key, pem: item.pem, passphrase: item.passphrase));
    }
    return ids;
  }

  void _planHosts(Store store, Map<String, String> keyIds) {
    final mapping = <String, String>{};
    final local = {for (final p in store.profiles) p.id: p};
    final aliases = {
      for (final p in store.profiles)
        (p.host.toLowerCase(), p.user, p.port, p.name): p.id,
    };
    for (final source in document.profiles) {
      final normalized = SshProfile.normalizeHost(source.host);
      if (normalized == null ||
          source.user.trim().isEmpty ||
          source.port < 1 ||
          source.port > 65535 ||
          mapping.containsKey(source.id)) {
        throw const FormatException('Invalid profile');
      }
      final host = source.copy()..host = normalized;
      final existing = local[host.id];
      final alias = (normalized.toLowerCase(), host.user, host.port, host.name);
      if (existing != null && existing.sameEndpoint(host)) {
        mapping[source.id] = existing.id;
        if (jsonEncode(existing.toJson()) == jsonEncode(host.toJson())) {
          duplicateHosts++;
        } else {
          updated.add(host);
        }
      } else if (aliases.containsKey(alias)) {
        mapping[source.id] = aliases[alias]!;
        duplicateHosts++;
      } else {
        // A reused ID for a different server must never replace a local
        // account, its credentials, or its open tabs.
        final fresh = existing == null
            ? host
            : SshProfile.fromJson(host.toJson()..remove('id'));
        mapping[source.id] = fresh.id;
        aliases[alias] = fresh.id;
        added.add(fresh);
      }
    }
    for (final host in [...added, ...updated]) {
      final keyId = host.keyId;
      if (keyId != null) {
        host.keyId = keyIds[keyId] ?? store.keyById(keyId)?.id;
        if (host.keyId == null) missingKeys++;
      }
      final jumpId = host.jumpHostId;
      if (jumpId != null) {
        host.jumpHostId = mapping[jumpId] ?? local[jumpId]?.id;
        if (host.jumpHostId == null) missingJumps++;
      }
    }
  }

  List<HostKeyEntry> hostKeysFor(RestoreOptions choices) => [
    if (choices.includeHostKeys) ...newHostKeys,
    if (choices.replaceHostKeys) ...changedHostKeys,
  ];

  bool hasChanges(RestoreOptions choices) =>
      added.isNotEmpty ||
      newKeys.isNotEmpty ||
      updated.any(choices.updates) ||
      (choices.includeSettings && document.settings != null) ||
      hostKeysFor(choices).isNotEmpty;

  Future<void> apply(
    Store store,
    AppSettings settings,
    RestoreOptions choices,
  ) async {
    final hosts = <SshProfile>[];
    final current = {for (final p in store.profiles) p.id: p};
    for (final source in [...added, ...updated.where(choices.updates)]) {
      final host = source.copy();
      final existing = current[host.id];
      if (existing != null && !existing.sameEndpoint(host)) {
        throw StateError('Saved host changed');
      }
      if (!choices.includeCommands) {
        host.startupCommand = existing?.startupCommand ?? '';
        host.forwards = existing?.copy().forwards ?? [];
      }
      hosts.add(host);
      current[host.id] = host;
    }
    // Reject circular or invalid routes before importing any private material.
    final checked = <String>{};
    for (final host in hosts) {
      String? id = host.id;
      final path = <String>{};
      while (id != null && !checked.contains(id)) {
        if (!path.add(id) || !current.containsKey(id)) {
          throw const FormatException('Invalid jump host route');
        }
        id = current[id]!.jumpHostId;
      }
      checked.addAll(path);
    }
    final keys = hostKeysFor(choices);
    final changes = <String, Map<String, String>>{};
    for (final entry in keys) {
      (changes[entry.host] ??= {})[entry.type] = entry.fingerprint;
    }
    final settingsSnapshot = settings.toJson();
    var settingsApplied = false;
    try {
      // Apply settings first. If storage fails afterwards, restore the exact
      // previous settings snapshot before surfacing the import failure.
      if (choices.includeSettings && document.settings != null) {
        await settings.applyBackup(document.settings!);
        settingsApplied = true;
      }
      await store.applyImport(
        incomingProfiles: hosts,
        incomingKeys: [
          for (final key in newKeys)
            (key: key.key, pem: key.pem, passphrase: key.passphrase),
        ],
        incomingKnownHosts: changes,
        replaceKnownHosts: choices.replaceHostKeys,
      );
    } catch (_) {
      if (settingsApplied) {
        try {
          await settings.applyBackup(settingsSnapshot);
        } catch (_) {
          // Keep the original import error. The settings writer has already
          // attempted its own rollback and reports the failure to the caller.
        }
      }
      rethrow;
    }
  }
}
