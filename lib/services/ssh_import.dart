import 'dart:convert';

import '../models/profile.dart';
import 'tabby_import.dart';

/// Import formats that can be converted into connection profiles without
/// importing passwords or private-key material.
enum SshImportSource {
  tabby,
  openssh,
  termius,
  putty,
  securecrt,
  mobaxterm,
  json,
  csv,
  uriList,
}

class SshImportResult {
  const SshImportResult({
    required this.profiles,
    required this.source,
    this.warnings = const [],
    this.unresolvedJumps = 0,
    this.keyLogins = 0,
  });

  final List<SshProfile> profiles;
  final SshImportSource source;
  final List<String> warnings;
  final int unresolvedJumps;
  final int keyLogins;
}

/// Imports the formats people most often have when moving from another SSH
/// client. Unknown secrets and key paths are reported as warnings and are
/// never copied into Nabby profiles.
class SshImport {
  static SshImportResult parse(String text, {String? fileName}) {
    final value = text.trim();
    if (value.isEmpty) throw const FormatException('Empty import file');

    if (_looksLikePutty(value, fileName)) return _putty(value);
    if (_looksLikeSecureCrt(value, fileName)) {
      return _secureCrt(value, fileName);
    }
    if (_looksLikeMobaXterm(value, fileName)) return _mobaXterm(value);
    if (value.startsWith('{') || value.startsWith('[')) {
      if (_looksLikeTermius(value, fileName)) return _termius(value);
      return _json(value);
    }
    if (_looksLikeOpenSsh(value, fileName)) return _openSsh(value);
    if (_looksLikeTabby(value)) {
      final profiles = TabbyImport.parse(value);
      return SshImportResult(
        profiles: profiles,
        source: SshImportSource.tabby,
        warnings: List<String>.of(TabbyImport.lastWarnings),
        unresolvedJumps: TabbyImport.unresolvedJumps,
        keyLogins: TabbyImport.keyLogins,
      );
    }
    if (_looksLikeCsv(value)) return _csv(value);
    return _uriList(value);
  }

  static bool _looksLikeTabby(String text) =>
      RegExp(r'(^|\n)\s*(profiles|groups)\s*:', multiLine: true).hasMatch(text);

  static bool _looksLikeTermius(String text, String? fileName) {
    final lower = fileName?.toLowerCase() ?? '';
    if (lower.contains('termius')) return true;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return false;
      return decoded.containsKey('folders') &&
          (decoded.containsKey('hosts') || decoded.containsKey('connections'));
    } catch (_) {
      return false;
    }
  }

  static bool _looksLikePutty(String text, String? fileName) {
    final lower = fileName?.toLowerCase() ?? '';
    return lower.endsWith('.reg') ||
        text.contains(r'SimonTatham\PuTTY\Sessions');
  }

  static bool _looksLikeSecureCrt(String text, String? fileName) {
    final lower = fileName?.toLowerCase() ?? '';
    return lower.endsWith('.ini') &&
            RegExp(
              r'[SD]:"(?:Hostname|Username|Port)',
              caseSensitive: false,
            ).hasMatch(text) ||
        RegExp(
          r'[SD]:"(?:Hostname|Username|Port)',
          caseSensitive: false,
        ).hasMatch(text);
  }

  static bool _looksLikeMobaXterm(String text, String? fileName) {
    final lower = fileName?.toLowerCase() ?? '';
    return lower.endsWith('.mxtsessions') ||
        text.contains('#109#') ||
        text.contains('MobaXterm') && text.contains('[Bookmarks]');
  }

  static bool _looksLikeOpenSsh(String text, String? fileName) =>
      fileName?.toLowerCase().endsWith('/config') == true ||
      fileName?.toLowerCase().endsWith('ssh_config') == true ||
      RegExp(
        r'(^|\n)\s*(Host|HostName|ProxyJump|LocalForward|RemoteForward|DynamicForward)\s+',
        multiLine: true,
      ).hasMatch(text);

  static bool _looksLikeCsv(String text) {
    final first = text.split(RegExp(r'\r?\n')).first.toLowerCase();
    return first.contains(',') &&
        (first.contains('host') || first.contains('server')) &&
        (first.contains('user') ||
            first.contains('username') ||
            first.contains('port') ||
            first.contains('name'));
  }

  static SshImportResult _json(String text) {
    final decoded = jsonDecode(text);
    if (decoded is Map && decoded['app'] == 'nabby') {
      throw const FormatException(
        'This is a Nabby backup. Use Restore backup.',
      );
    }
    return _jsonList(decoded, SshImportSource.json);
  }

  static SshImportResult _jsonList(
    dynamic decoded,
    SshImportSource source, {
    Map<String, String> groups = const {},
  }) {
    final list = decoded is List
        ? decoded
        : decoded is Map
        ? (decoded['profiles'] ??
              decoded['hosts'] ??
              decoded['servers'] ??
              decoded['connections'] ??
              decoded['sessions'] ??
              decoded['items'])
        : null;
    if (list is! List) {
      throw const FormatException('Unsupported JSON SSH export');
    }
    final profiles = <SshProfile>[];
    for (final item in list) {
      if (item is! Map) continue;
      final raw = Map<String, dynamic>.from(item);
      final p = _fromMap(raw);
      if (p != null) {
        final folder = raw['folderId'] ?? raw['folder'] ?? raw['folder_id'];
        if (p.group.isEmpty && folder != null) {
          p.group = groups['$folder'] ?? '$folder';
        }
        profiles.add(p);
      }
    }
    if (profiles.isEmpty) throw const FormatException('No SSH hosts found');
    return SshImportResult(profiles: profiles, source: source);
  }

  static SshImportResult _termius(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('Unsupported Termius export');
    }
    final groups = <String, String>{};
    final folders = decoded['folders'];
    if (folders is List) {
      for (final item in folders) {
        if (item is Map && item['id'] != null) {
          groups['${item['id']}'] = '${item['name'] ?? item['title'] ?? ''}';
        }
      }
    }
    return _jsonList(decoded, SshImportSource.termius, groups: groups);
  }

  static SshImportResult _putty(String text) {
    final sections = <String, Map<String, String>>{};
    String? section;
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      final match = RegExp(r'^\[.*?Sessions\\(.+)\]$').firstMatch(line);
      if (match != null) {
        section = _registryDecode(match.group(1)!);
        sections[section] = {};
        continue;
      }
      if (section == null) continue;
      final pair = RegExp(r'^"([^"]+)"=(.*)$').firstMatch(line);
      if (pair != null) {
        sections[section]![pair.group(1)!] = _registryDecode(pair.group(2)!);
      }
    }
    final profiles = <SshProfile>[];
    final warnings = <String>[];
    for (final entry in sections.entries) {
      final values = entry.value;
      final host = values['HostName']?.trim();
      if (host == null || host.isEmpty) continue;
      final p = SshProfile(
        name: entry.key,
        group: 'PuTTY',
        host: host,
        port: int.tryParse(values['PortNumber'] ?? '') ?? 22,
        user: values['UserName']?.trim().isNotEmpty == true
            ? values['UserName']!.trim()
            : 'root',
        startupCommand: values['RemoteCommand'] ?? '',
      );
      final keyFile = values['PublicKeyFile'];
      if (keyFile != null && keyFile.isNotEmpty) {
        warnings.add(
          '${entry.key} uses a PuTTY key file. Import the private key separately.',
        );
      }
      _puttyForwards(values['PortForwardings'], p);
      profiles.add(p);
    }
    if (profiles.isEmpty) {
      throw const FormatException('No PuTTY SSH sessions found');
    }
    return SshImportResult(
      profiles: profiles,
      source: SshImportSource.putty,
      warnings: warnings,
    );
  }

  static String _registryDecode(String value) {
    var result = value.trim();
    if (result.startsWith('dword:')) {
      return int.tryParse(result.substring(6), radix: 16)?.toString() ?? '';
    }
    if (result.startsWith('"') && result.endsWith('"')) {
      result = result.substring(1, result.length - 1);
    }
    result = result.replaceAll(r'\\', r'\');
    try {
      return Uri.decodeComponent(result);
    } catch (_) {
      return result;
    }
  }

  static void _puttyForwards(String? raw, SshProfile profile) {
    if (raw == null || raw.isEmpty) return;
    for (final item in raw.split(';')) {
      if (item.length < 3) continue;
      final kind = switch (item[0].toUpperCase()) {
        'R' => ForwardType.remote,
        'D' => ForwardType.dynamic,
        _ => ForwardType.local,
      };
      final separator = item.indexOf('=');
      if (separator < 2) continue;
      final local = _endpoint(item.substring(1, separator));
      if (local == null) continue;
      if (kind == ForwardType.dynamic) {
        profile.forwards.add(
          PortForward(type: kind, host: local.$1, port: local.$2),
        );
        continue;
      }
      final target = _endpoint(item.substring(separator + 1));
      if (target == null) continue;
      profile.forwards.add(
        PortForward(
          type: kind,
          host: local.$1,
          port: local.$2,
          targetAddress: target.$1,
          targetPort: target.$2,
        ),
      );
    }
  }

  static SshImportResult _secureCrt(String text, String? fileName) {
    final values = <String, String>{};
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final match = RegExp(r'^([SD]):"([^"]+)"=(.*)$').firstMatch(raw.trim());
      if (match != null) {
        var value = _registryDecode(match.group(3)!);
        if (match.group(1) == 'D' &&
            RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(value)) {
          value = int.parse(value, radix: 16).toString();
        }
        values[match.group(2)!.toLowerCase()] = value;
      }
    }
    final host = values['hostname'] ?? values['host'];
    if (host == null || host.isEmpty) {
      throw const FormatException('No SecureCRT SSH session found');
    }
    final key = values['publickeyfile'] ?? values['identityfile'];
    final profile = SshProfile(
      name:
          values['session name'] ??
          values['sessionname'] ??
          _fileStem(fileName),
      group: 'SecureCRT',
      host: host,
      port: int.tryParse(values['port'] ?? '') ?? 22,
      user: values['username']?.isNotEmpty == true
          ? values['username']!
          : 'root',
      startupCommand: values['remotecommand'] ?? '',
    );
    return SshImportResult(
      profiles: [profile],
      source: SshImportSource.securecrt,
      warnings: [
        if (key != null && key.isNotEmpty)
          'SecureCRT uses a key file. Import the private key separately.',
      ],
    );
  }

  static SshImportResult _mobaXterm(String text) {
    final profiles = <SshProfile>[];
    final warnings = <String>[];
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('[')) {
        continue;
      }
      final separator = line.indexOf('=');
      final name = separator > 0
          ? line.substring(0, separator).trim()
          : 'MobaXterm';
      final value = separator > 0 ? line.substring(separator + 1) : line;
      final encoded = RegExp(
        r'#109#\d+%([^%]+)%([0-9]+)%([^%]*)',
      ).firstMatch(value);
      if (encoded != null) {
        profiles.add(
          SshProfile(
            name: name,
            group: 'MobaXterm',
            host: encoded.group(1)!,
            user: encoded.group(3)!.isEmpty ? 'root' : encoded.group(3)!,
            port: int.tryParse(encoded.group(2)!) ?? 22,
          ),
        );
        continue;
      }
      final command =
          RegExp(
            r'\bssh(?:\.exe)?\s+(.+)$',
            caseSensitive: false,
          ).firstMatch(value)?.group(1) ??
          value;
      final address = RegExp(
        r'(\w[\w.-]*)@(\[[^\]]+\]|[\w.-]+)(?::(\d+))?',
      ).firstMatch(command);
      final hostOnly = address == null
          ? RegExp(
              r'(?<![-\w])([\w.-]+)(?::(\d+))?(?![-\w])',
            ).firstMatch(command)
          : null;
      if (address == null && hostOnly == null) continue;
      final host = address?.group(2) ?? hostOnly!.group(1)!;
      final user = address?.group(1) ?? 'root';
      final optionPort = RegExp(
        r'(?:^|\s)-p\s+(\d+)',
      ).firstMatch(command)?.group(1);
      final port =
          int.tryParse(
            address?.group(3) ?? hostOnly?.group(2) ?? optionPort ?? '',
          ) ??
          22;
      profiles.add(
        SshProfile(
          name: name,
          group: 'MobaXterm',
          host: host,
          user: user,
          port: port,
        ),
      );
    }
    if (profiles.isEmpty) {
      throw const FormatException('No MobaXterm SSH sessions found');
    }
    warnings.add(
      'MobaXterm session options were imported as connection details only.',
    );
    return SshImportResult(
      profiles: profiles,
      source: SshImportSource.mobaxterm,
      warnings: warnings,
    );
  }

  static String _fileStem(String? fileName) {
    final name = fileName?.split(RegExp(r'[/\\]')).last ?? 'SecureCRT session';
    return name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  }

  static SshProfile? _fromMap(Map<String, dynamic> raw) {
    final nested = raw['options'] ?? raw['connection'] ?? raw['ssh'] ?? raw;
    if (nested is! Map) return null;
    final m = Map<String, dynamic>.from(nested);
    final host = '${m['host'] ?? m['hostname'] ?? m['address'] ?? ''}'.trim();
    if (host.isEmpty) return null;
    final user = '${m['user'] ?? m['username'] ?? m['login'] ?? 'root'}'.trim();
    final port = int.tryParse('${m['port'] ?? 22}') ?? 22;
    final p = SshProfile(
      name: '${raw['name'] ?? raw['title'] ?? raw['label'] ?? host}',
      group: '${raw['group'] ?? raw['folder'] ?? raw['category'] ?? ''}',
      host: host,
      port: port,
      user: user,
      auth: switch ('${m['auth'] ?? m['authentication'] ?? ''}'.toLowerCase()) {
        'password' => AuthType.password,
        'keyboardinteractive' ||
        'keyboard-interactive' ||
        'otp' => AuthType.keyboardInteractive,
        _ => AuthType.auto,
      },
    );
    final forwards = m['forwardedPorts'] ?? m['portForwards'] ?? m['forwards'];
    if (forwards is List) {
      for (final entry in forwards) {
        if (entry is Map) {
          final f = Map<String, dynamic>.from(entry);
          final target =
              '${f['targetAddress'] ?? f['targetHost'] ?? '127.0.0.1'}';
          p.forwards.add(
            PortForward(
              type: switch ('${f['type'] ?? 'local'}'.toLowerCase()) {
                'remote' => ForwardType.remote,
                'dynamic' || 'socks' => ForwardType.dynamic,
                _ => ForwardType.local,
              },
              host: '${f['host'] ?? f['bindAddress'] ?? '127.0.0.1'}',
              port: int.tryParse('${f['port'] ?? f['localPort'] ?? 0}') ?? 0,
              targetAddress: target,
              targetPort:
                  int.tryParse('${f['targetPort'] ?? f['remotePort'] ?? 0}') ??
                  0,
              description: '${f['description'] ?? ''}',
            ),
          );
        }
      }
    }
    final startup = m['startupCommand'] ?? m['startup'] ?? m['command'];
    if (startup is String) p.startupCommand = startup;
    return p;
  }

  static SshImportResult _csv(String text) {
    final rows = _csvRows(text);
    if (rows.length < 2) throw const FormatException('No SSH hosts found');
    final headers = rows.first.map((v) => v.trim().toLowerCase()).toList();
    String? field(List<String> row, List<String> names) {
      for (final name in names) {
        final i = headers.indexOf(name);
        if (i >= 0 && i < row.length && row[i].trim().isNotEmpty) {
          return row[i].trim();
        }
      }
      return null;
    }

    final profiles = <SshProfile>[];
    for (final row in rows.skip(1)) {
      final host = field(row, ['host', 'hostname', 'address', 'server']);
      if (host == null) continue;
      profiles.add(
        SshProfile(
          name: field(row, ['name', 'title', 'label']) ?? host,
          group: field(row, ['group', 'folder', 'category']) ?? '',
          host: host,
          port: int.tryParse(field(row, ['port']) ?? '22') ?? 22,
          user: field(row, ['user', 'username', 'login']) ?? 'root',
        ),
      );
    }
    if (profiles.isEmpty) throw const FormatException('No SSH hosts found');
    return SshImportResult(profiles: profiles, source: SshImportSource.csv);
  }

  static List<List<String>> _csvRows(String text) {
    final rows = <List<String>>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) continue;
      final row = <String>[];
      var current = StringBuffer();
      var quoted = false;
      for (var i = 0; i < line.length; i++) {
        final c = line[i];
        if (c == '"') {
          if (quoted && i + 1 < line.length && line[i + 1] == '"') {
            current.write('"');
            i++;
          } else {
            quoted = !quoted;
          }
        } else if (c == ',' && !quoted) {
          row.add(current.toString());
          current = StringBuffer();
        } else {
          current.write(c);
        }
      }
      row.add(current.toString());
      rows.add(row);
    }
    return rows;
  }

  static SshImportResult _uriList(String text) {
    final profiles = <SshProfile>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      final value = line.trim();
      if (value.isEmpty || value.startsWith('#')) continue;
      final p = SshProfile.parseQuick(value);
      if (p != null) {
        p.name = p.address;
        profiles.add(p);
      }
    }
    if (profiles.isEmpty) throw const FormatException('No SSH addresses found');
    return SshImportResult(profiles: profiles, source: SshImportSource.uriList);
  }

  static SshImportResult _openSsh(String text) {
    final blocks = <_ConfigBlock>[];
    _ConfigBlock? current;
    final warnings = <String>[];
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = _split(line);
      if (parts.isEmpty) continue;
      final key = parts.first.toLowerCase();
      final values = parts.skip(1).toList();
      if (key == 'host') {
        current = _ConfigBlock(values);
        blocks.add(current);
      } else if (current == null) {
        warnings.add('Ignored global SSH setting: ${parts.first}');
      } else if (key == 'include' || key == 'proxycommand') {
        warnings.add(
          'Some SSH config directives were skipped (${parts.first}).',
        );
      } else {
        current.values[key] = values;
      }
    }
    final wildcard = blocks.where((b) => b.aliases.any(_isWildcard)).toList();
    final named = blocks
        .where((b) => b.aliases.any((a) => !_isWildcard(a)))
        .toList();
    final byAlias = <String, SshProfile>{};
    final refs = <SshProfile, String>{};
    for (final block in named) {
      for (final alias in block.aliases.where((a) => !_isWildcard(a))) {
        final values = <String, String>{};
        for (final b in [...wildcard, block]) {
          for (final e in b.values.entries) {
            if (!values.containsKey(e.key) && e.value.isNotEmpty) {
              values[e.key] = e.value.first;
            }
          }
        }
        final host = values['hostname'] ?? alias;
        final p = SshProfile(
          name: alias,
          group: 'OpenSSH',
          host: host,
          port: int.tryParse(values['port'] ?? '22') ?? 22,
          user: values['user'] ?? 'root',
          auth: AuthType.auto,
          keepaliveInterval:
              int.tryParse(values['serveraliveinterval'] ?? '30') ?? 30,
          readyTimeout: int.tryParse(values['connecttimeout'] ?? '20') ?? 20,
        );
        for (final b in [...wildcard, block]) {
          for (final entry in b.values.entries) {
            final f = _forward(entry.key, entry.value.join(' '));
            if (f != null && !p.forwards.any((x) => x.label == f.label)) {
              p.forwards.add(f);
            }
          }
        }
        if (values.containsKey('identityfile')) {
          warnings.add(
            '$alias uses IdentityFile. Import the private key separately.',
          );
        }
        final jump = values['proxyjump'];
        if (jump != null && jump != 'none') {
          refs[p] = jump.split(',').first.trim();
        }
        byAlias[alias] = p;
      }
    }
    for (final entry in refs.entries) {
      final jump = byAlias[entry.value];
      if (jump == null) {
        warnings.add(
          '${entry.key.name} references missing jump host ${entry.value}.',
        );
      } else {
        entry.key.jumpHostId = jump.id;
      }
    }
    if (byAlias.isEmpty) {
      throw const FormatException('No named SSH hosts found');
    }
    return SshImportResult(
      profiles: byAlias.values.toList(),
      source: SshImportSource.openssh,
      warnings: warnings.toSet().toList(),
    );
  }

  static bool _isWildcard(String value) =>
      value.contains('*') || value.contains('?') || value.startsWith('!');

  static List<String> _split(String line) =>
      line.split(RegExp(r'\s+')).where((v) => v.isNotEmpty).toList();

  static PortForward? _forward(String key, String value) {
    final kind = switch (key) {
      'localforward' => ForwardType.local,
      'remoteforward' => ForwardType.remote,
      'dynamicforward' => ForwardType.dynamic,
      _ => null,
    };
    if (kind == null) return null;
    final tokens = _split(value);
    if (tokens.isEmpty) return null;
    final bind = _endpoint(tokens.first);
    if (bind == null) return null;
    if (kind == ForwardType.dynamic) {
      return PortForward(type: kind, host: bind.$1, port: bind.$2);
    }
    if (tokens.length < 2) return null;
    final target = _endpoint(tokens.last);
    if (target == null) return null;
    return PortForward(
      type: kind,
      host: bind.$1,
      port: bind.$2,
      targetAddress: target.$1,
      targetPort: target.$2,
    );
  }

  static (String, int)? _endpoint(String value) {
    if (value.startsWith('[')) {
      final end = value.indexOf(']');
      if (end < 0 || end + 2 > value.length || value[end + 1] != ':') {
        return null;
      }
      return (
        value.substring(1, end),
        int.tryParse(value.substring(end + 2)) ?? 0,
      );
    }
    final i = value.lastIndexOf(':');
    if (i < 1) return ('127.0.0.1', int.tryParse(value) ?? 0);
    return (value.substring(0, i), int.tryParse(value.substring(i + 1)) ?? 0);
  }
}

class _ConfigBlock {
  _ConfigBlock(this.aliases);
  final List<String> aliases;
  final values = <String, List<String>>{};
}
