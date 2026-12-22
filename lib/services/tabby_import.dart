import 'package:yaml/yaml.dart';

import '../models/profile.dart';

/// Imports SSH profiles from a Tabby desktop `config.yaml`.
/// Passwords stay in the desktop keychain and private keys are file paths there,
/// so only connection details, groups, jump hosts and port forwards come across.
class TabbyImport {
  /// Human-readable notes from the last [parse] call (unresolved jump hosts,
  /// key logins imported as Auto, ...).
  static final List<String> lastWarnings = [];
  static int unresolvedJumps = 0;
  static int keyLogins = 0;

  static List<SshProfile> parse(String yamlText) {
    lastWarnings.clear();
    unresolvedJumps = 0;
    keyLogins = 0;
    final doc = loadYaml(yamlText);
    if (doc is! YamlMap) throw const FormatException('Not a Tabby config file');
    final groupNodes = <String, ({String name, String? parent})>{};
    final groups = doc['groups'];
    if (groups is YamlList) {
      for (final g in groups) {
        if (g is YamlMap && g['id'] != null) {
          groupNodes['${g['id']}'] = (
            name: '${g['name'] ?? ''}',
            parent: g['parentGroupId']?.toString(),
          );
        }
      }
    }

    /// Resolves nested groups to `Parent/Child` paths.
    String groupPath(String id) {
      final parts = <String>[];
      final seen = <String>{};
      String? current = id;
      while (current != null && current.isNotEmpty && seen.add(current)) {
        final node = groupNodes[current];
        if (node == null) {
          // Unknown id: keep the raw value (it may be a plain group name).
          if (parts.isEmpty) parts.insert(0, current);
          break;
        }
        if (node.name.isNotEmpty) parts.insert(0, node.name);
        current = node.parent;
      }
      return parts.join('/');
    }

    final list = doc['profiles'];
    if (list is! YamlList) return [];

    final result = <SshProfile>[];
    final tabbyIds = <String, SshProfile>{};
    final jumpRefs = <SshProfile, String>{};
    for (final item in list) {
      if (item is! YamlMap || item['type'] != 'ssh') continue;
      final o = item['options'];
      if (o is! YamlMap || o['host'] == null) continue;
      final groupRaw = '${item['group'] ?? ''}';
      final auth = switch (o['auth']) {
        'password' => AuthType.password,
        'keyboardInteractive' => AuthType.keyboardInteractive,
        // Keys are not imported, so key auth would leave the profile unable to
        // authenticate; Auto still uses a key once the user adds one.
        'publicKey' => AuthType.auto,
        _ => AuthType.auto,
      };
      if (o['auth'] == 'publicKey') keyLogins++;
      final p = SshProfile(
        name: '${item['name'] ?? ''}',
        group: groupRaw.isEmpty ? '' : groupPath(groupRaw),
        host: '${o['host']}',
        port: (o['port'] as int?) ?? 22,
        user: '${o['user'] ?? 'root'}',
        auth: auth,
        keepaliveInterval: ((o['keepaliveInterval'] as int?) ?? 30000) ~/ 1000,
        readyTimeout: ((o['readyTimeout'] as int?) ?? 20000) ~/ 1000,
      );
      final fwds = o['forwardedPorts'];
      if (fwds is YamlList) {
        for (final f in fwds) {
          if (f is! YamlMap) continue;
          p.forwards.add(PortForward(
            type: switch (f['type']) {
              'Remote' => ForwardType.remote,
              'Dynamic' => ForwardType.dynamic,
              _ => ForwardType.local,
            },
            host: '${f['host'] ?? '127.0.0.1'}',
            port: (f['port'] as int?) ?? 0,
            targetAddress: '${f['targetAddress'] ?? '127.0.0.1'}',
            targetPort: (f['targetPort'] as int?) ?? 0,
            description: '${f['description'] ?? ''}',
          ));
        }
      }
      final scripts = o['scripts'];
      if (scripts is YamlList) {
        p.startupCommand = scripts
            .whereType<YamlMap>()
            .where((s) => s['send'] != null && s['expect'] == null)
            .map((s) => '${s['send']}')
            .join('\n');
      }
      if (item['id'] != null) tabbyIds['${item['id']}'] = p;
      if (o['jumpHost'] != null) jumpRefs[p] = '${o['jumpHost']}';
      result.add(p);
    }
    jumpRefs.forEach((p, ref) {
      final target = tabbyIds[ref];
      if (target != null) {
        p.jumpHostId = target.id;
      } else {
        unresolvedJumps++;
      }
    });
    if (unresolvedJumps > 0) {
      lastWarnings.add(
          '$unresolvedJumps jump host(s) were not found; those hosts connect directly.');
    }
    if (keyLogins > 0) {
      lastWarnings.add(
          '$keyLogins key login(s) imported as Auto: add a key or password to use them.');
    }
    return result;
  }
}
