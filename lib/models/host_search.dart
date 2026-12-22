import 'profile.dart';

/// The search field doubles as a connection field. A submitted address can
/// select a saved profile only if the endpoint identifies it unambiguously.
class HostSearch {
  HostSearch._(this.matches, {this.saved, this.quick});

  final List<SshProfile> matches;
  final SshProfile? saved;
  final SshProfile? quick;

  factory HostSearch(List<SshProfile> profiles, String input) {
    final text = input.trim();
    final q = text.toLowerCase();
    final byId = {for (final p in profiles) p.id: p};
    final parsed = SshProfile.parseQuick(text);
    final explicit = text.contains(RegExp(r'[@:\[\]]'));
    final exact = <SshProfile>[];
    final matches = <SshProfile>[];

    for (final p in profiles) {
      final name = p.name.toLowerCase();
      final host = p.host.toLowerCase();
      final jump = byId[p.jumpHostId];
      final isExact = explicit
          ? parsed != null &&
                (text.contains('@')
                    ? p.sameEndpoint(parsed)
                    : host == parsed.host.toLowerCase() &&
                          p.port == parsed.port)
          : q.isNotEmpty && (name == q || host == q);
      if (isExact) exact.add(p);
      if (isExact ||
          q.isEmpty ||
          name.contains(q) ||
          host.contains(q) ||
          p.user.toLowerCase().contains(q) ||
          p.group.toLowerCase().contains(q) ||
          p.address.toLowerCase().contains(q) ||
          '$host:${p.port}'.contains(q) ||
          (jump != null && jump.displayName.toLowerCase().contains(q))) {
        matches.add(p);
      }
    }
    matches.sort(
      (a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    if (q.isEmpty) return HostSearch._(matches);
    if (exact.isNotEmpty) {
      return HostSearch._(matches, saved: exact.singleOrNull);
    }
    if (explicit || matches.isEmpty) {
      return HostSearch._(matches, quick: parsed);
    }
    // Never pick an arbitrary server from several partial matches.
    return HostSearch._(matches, saved: matches.singleOrNull);
  }
}
