import 'package:uuid/uuid.dart';

enum AuthType { auto, password, publicKey, keyboardInteractive }

enum ForwardType { local, remote, dynamic }

class PortForward {
  PortForward({
    required this.type,
    this.host = '127.0.0.1',
    required this.port,
    this.targetAddress = '127.0.0.1',
    this.targetPort = 0,
    this.description = '',
  });

  ForwardType type;
  String host;
  int port;
  String targetAddress;
  int targetPort;
  String description;

  String get label => switch (type) {
        ForwardType.local => 'L $host:$port → $targetAddress:$targetPort',
        ForwardType.remote => 'R $host:$port → $targetAddress:$targetPort',
        ForwardType.dynamic => 'D SOCKS $host:$port',
      };

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'host': host,
        'port': port,
        'targetAddress': targetAddress,
        'targetPort': targetPort,
        'description': description,
      };

  factory PortForward.fromJson(Map<String, dynamic> j) => PortForward(
        type: ForwardType.values.firstWhere((t) => t.name == j['type'],
            orElse: () => ForwardType.local),
        host: _readNonEmpty(j['host'], '127.0.0.1'),
        port: _readInt(j['port'], 0, min: 0, max: 65535),
        targetAddress: _readNonEmpty(j['targetAddress'], '127.0.0.1'),
        targetPort: _readInt(j['targetPort'], 0, min: 0, max: 65535),
        description: _readString(j['description']),
      );
}

int _readInt(dynamic v, int fallback, {int min = -0x80000000, int max = 0x7fffffff}) {
  int? n;
  if (v is int) {
    n = v;
  } else if (v is num) {
    if (v.isFinite) n = v.toInt();
  } else if (v is String) {
    n = int.tryParse(v.trim());
  }
  if (n == null) return fallback;
  if (n < min) return min;
  if (n > max) return max;
  return n;
}

String _readString(dynamic v, [String fallback = '']) =>
    v is String ? v : fallback;

String _readNonEmpty(dynamic v, String fallback) =>
    v is String && v.isNotEmpty ? v : fallback;

String? _readId(dynamic v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

DateTime? _readDate(dynamic v) =>
    v is String ? DateTime.tryParse(v) : null;

List<PortForward> _readForwards(dynamic v) {
  if (v is! List) return [];
  final out = <PortForward>[];
  for (final e in v) {
    try {
      if (e is Map) out.add(PortForward.fromJson(Map<String, dynamic>.from(e)));
    } catch (_) {
      // Skip malformed entries instead of failing the whole profile.
    }
  }
  return out;
}

/// An SSH connection profile, modelled after Tabby's `SSHProfileOptions`.
/// Secrets (password) live in secure storage, keyed by [id].
class SshProfile {
  SshProfile({
    String? id,
    this.name = '',
    this.group = '',
    this.host = '',
    this.port = 22,
    this.user = 'root',
    this.auth = AuthType.auto,
    this.keyId,
    this.color,
    this.jumpHostId,
    this.startupCommand = '',
    this.keepaliveInterval = 30,
    this.readyTimeout = 20,
    this.term = 'xterm-256color',
    this.colorScheme,
    this.isFavorite = false,
    this.lastUsed,
    List<PortForward>? forwards,
  })  : id = id ?? const Uuid().v4(),
        forwards = forwards ?? [];

  final String id;
  String name;
  String group;
  String host;
  int port;
  String user;
  AuthType auth;
  String? keyId;
  int? color;
  String? jumpHostId;
  String startupCommand;
  int keepaliveInterval;
  int readyTimeout;
  String term;
  String? colorScheme;
  bool isFavorite;
  DateTime? lastUsed;
  List<PortForward> forwards;

  String get displayName => name.isNotEmpty ? name : '$user@$host';
  String get address {
    final h = host.contains(':') ? '[$host]' : host;
    return port == 22 ? '$user@$h' : '$user@$h:$port';
  }

  SshProfile copy() => SshProfile.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'group': group,
        'host': host,
        'port': port,
        'user': user,
        'auth': auth.name,
        'keyId': keyId,
        'color': color,
        'jumpHostId': jumpHostId,
        'startupCommand': startupCommand,
        'keepaliveInterval': keepaliveInterval,
        'readyTimeout': readyTimeout,
        'term': term,
        'colorScheme': colorScheme,
        'isFavorite': isFavorite,
        'lastUsed': lastUsed?.toIso8601String(),
        'forwards': forwards.map((f) => f.toJson()).toList(),
      };

  factory SshProfile.fromJson(Map<String, dynamic> j) => SshProfile(
        id: _readId(j['id']),
        name: _readString(j['name']),
        group: _readString(j['group']),
        host: _readString(j['host']),
        port: _readInt(j['port'], 22, min: 1, max: 65535),
        user: _readNonEmpty(j['user'], 'root'),
        auth: AuthType.values.firstWhere((a) => a.name == j['auth'],
            orElse: () => AuthType.auto),
        keyId: _readId(j['keyId']),
        color: j['color'] is num ? (j['color'] as num).toInt() : null,
        jumpHostId: _readId(j['jumpHostId']),
        startupCommand: _readString(j['startupCommand']),
        keepaliveInterval: _readInt(j['keepaliveInterval'], 30, min: 0, max: 86400),
        readyTimeout: _readInt(j['readyTimeout'], 20, min: 1, max: 65535),
        term: _readNonEmpty(j['term'], 'xterm-256color'),
        colorScheme:
            j['colorScheme'] is String && (j['colorScheme'] as String).isNotEmpty
                ? j['colorScheme'] as String
                : null,
        isFavorite: j['isFavorite'] == true,
        lastUsed: _readDate(j['lastUsed']),
        forwards: _readForwards(j['forwards']),
      );

  /// Parses quick-connect strings like `user@host:2222` or `host`.
  /// Returns null for empty hosts or invalid ports.
  static SshProfile? parseQuick(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    // Drop an explicit scheme such as ssh://.
    s = s.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '').trim();
    if (s.isEmpty) return null;

    var user = 'root';
    var rest = s;
    final at = s.lastIndexOf('@');
    if (at >= 0) {
      user = s.substring(0, at).trim();
      rest = s.substring(at + 1).trim();
      if (user.isEmpty) user = 'root';
    }
    if (rest.isEmpty || rest.contains(RegExp(r'\s'))) return null;

    var port = 22;
    String host;
    if (rest.startsWith('[')) {
      final end = rest.indexOf(']');
      if (end < 0) return null;
      host = rest.substring(1, end).trim();
      final after = rest.substring(end + 1).trim();
      if (after.isNotEmpty) {
        if (!after.startsWith(':')) return null;
        final parsed = _parsePort(after.substring(1));
        if (parsed == null) return null;
        port = parsed;
      }
    } else {
      final colon = rest.lastIndexOf(':');
      if (colon >= 0 && rest.indexOf(':') == colon) {
        host = rest.substring(0, colon).trim();
        final parsed = _parsePort(rest.substring(colon + 1));
        if (parsed == null) return null;
        port = parsed;
      } else {
        // No port, or an unbracketed IPv6 literal.
        host = rest;
      }
    }
    if (host.isEmpty || host.contains(RegExp(r'\s'))) return null;
    return SshProfile(host: host, port: port, user: user);
  }

  static int? _parsePort(String raw) {
    final s = raw.trim();
    if (!RegExp(r'^\d+$').hasMatch(s)) return null;
    final n = int.tryParse(s);
    if (n == null || n < 1 || n > 65535) return null;
    return n;
  }
}

/// A stored private key. The PEM and passphrase live in secure storage.
class StoredKey {
  StoredKey({String? id, required this.name, this.publicKey = '', this.type = ''})
      : id = id ?? const Uuid().v4();

  final String id;
  String name;
  String publicKey;
  String type;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'publicKey': publicKey, 'type': type};

  factory StoredKey.fromJson(Map<String, dynamic> j) => StoredKey(
        id: _readId(j['id']),
        name: _readNonEmpty(j['name'], 'key'),
        publicKey: _readString(j['publicKey']),
        type: _readString(j['type']),
      );
}
