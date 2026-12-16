import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../models/profile.dart';
import '../ui/dialogs.dart';
import 'store.dart';

typedef LogFn = void Function(String line);

/// Builds an authenticated [SSHClient] for a profile: jump hosts, host key
/// verification, key/password/keyboard-interactive auth.
class SshConnector {
  SshConnector(this.store);

  final Store store;

  Future<List<SSHClient>> connect(SshProfile profile,
      {LogFn? log, void Function(String banner)? onBanner}) async {
    final chain = <SshProfile>[];
    var current = profile;
    final seen = <String>{profile.id};
    while (current.jumpHostId != null) {
      final jump = store.profileById(current.jumpHostId);
      if (jump == null) {
        throw Exception(
          'Jump host for ${current.displayName} was not found '
          '(id: ${current.jumpHostId})',
        );
      }
      if (!seen.add(jump.id)) throw Exception('Jump host loop detected');
      chain.insert(0, jump);
      current = jump;
    }
    chain.add(profile);

    final clients = <SSHClient>[];
    try {
      for (final p in chain) {
        final via = clients.isEmpty ? null : clients.last;
        log?.call(via == null
            ? 'Connecting to ${p.host}:${p.port}…'
            : 'Connecting to ${p.host}:${p.port} via ${chain[clients.length - 1].displayName}…');
        clients.add(await _connectOne(p, via: via, log: log, onBanner: onBanner));
      }
    } catch (_) {
      for (final c in clients.reversed) {
        try {
          await c.close();
        } catch (_) {}
      }
      rethrow;
    }
    return clients;
  }

  Future<SSHClient> _connectOne(SshProfile p,
      {SSHClient? via, LogFn? log, void Function(String)? onBanner}) async {
    final timeout = Duration(seconds: p.readyTimeout <= 0 ? 20 : p.readyTimeout);
    final identities = <SSHIdentity>[];
    if (p.auth == AuthType.auto || p.auth == AuthType.publicKey) {
      identities.addAll(await _loadIdentities(p, log));
    }
    String? storedPassword = await store.passwordFor(p.id);
    final hostPort = '${p.host}:${p.port}';
    final verifiedHostKeys = <String, bool>{};

    // dartssh2 marks the password method exhausted after one failure, and the
    // failed client owns (and closes) its socket, so a retry reconnects.
    const maxAttempts = 3;
    for (var attempt = 0;; attempt++) {
      final SSHSocket socket = via != null
          ? await via.forwardLocal(p.host, p.port).timeout(timeout)
          : await SSHSocket.connect(p.host, p.port, timeout: timeout);
      // Once the client is built it owns the socket; until then a failure
      // must close it here or the connection leaks.
      var socketOwnedByClient = false;
      var passwordTries = 0;
      var passwordSubmitted = false;
      var keyboardRounds = 0;
      String? pendingNewPassword;
      try {
        final client = SSHClient(
          socket,
          username: p.user,
          identities: identities,
          keepAliveInterval: p.keepaliveInterval > 0
              ? Duration(seconds: p.keepaliveInterval)
              : null,
          handshakeTimeout: timeout,
          authTimeout: timeout,
          onVerifyHostKey: (type, fpBytes) async {
            final fp = utf8.decode(fpBytes);
            final value = '$type $fp';
            final cached = verifiedHostKeys[value];
            if (cached != null) return cached;
            final known = store.knownHostFor(hostPort, type);
            if (known == fp) return verifiedHostKeys[value] = true;
            final decision = await confirmHostKey(
              host: hostPort,
              type: type,
              fingerprint: fp,
              previous: known,
            );
            if (decision == HostKeyDecision.acceptAndSave) {
              await store.setKnownHost(hostPort, type, fp);
            }
            if (decision == HostKeyDecision.reject) {
              log?.call('Host key rejected');
            }
            return verifiedHostKeys[value] = decision != HostKeyDecision.reject;
          },
          onUserauthBanner: onBanner,
          onPasswordRequest: (p.auth == AuthType.publicKey)
              ? null
              : () async {
                  passwordTries++;
                  if (storedPassword != null && passwordTries == 1) {
                    passwordSubmitted = true;
                    return storedPassword;
                  }
                  if (passwordTries > 3) return null;
                  final r = await promptSecret(
                    title: 'Password for ${p.address}',
                    message: attempt > 0 || passwordTries > 1
                        ? 'Authentication failed, try again.'
                        : null,
                  );
                  if (r == null || r.value.isEmpty) return null;
                  passwordSubmitted = true;
                  if (r.remember) {
                    await store.savePassword(p.id, r.value);
                    storedPassword = r.value;
                  }
                  return r.value;
                },
          onChangePasswordRequest: (p.auth == AuthType.publicKey)
              ? null
              : (prompt) async {
                  final response = await promptPasswordChange(prompt);
                  if (response == null) return null;
                  storedPassword = response.newPassword;
                  pendingNewPassword = response.newPassword;
                  return response;
                },
          onUserInfoRequest: (p.auth == AuthType.publicKey)
              ? null
              : (request) async {
                  // Bound a server that keeps asking for more rounds.
                  if (++keyboardRounds > 3) return null;
                  // Answer a single hidden "Password:" prompt with the stored password once.
                  if (request.prompts.length == 1 &&
                      !request.prompts.first.echo &&
                      request.prompts.first.promptText
                          .toLowerCase()
                          .contains('password') &&
                      storedPassword != null &&
                      passwordTries == 0) {
                    passwordTries++;
                    passwordSubmitted = true;
                    return [storedPassword!];
                  }
                  passwordTries++;
                  return keyboardInteractive(request);
                },
        );
        socketOwnedByClient = true;
        try {
          await client.authenticated;
          final newPassword = pendingNewPassword;
          if (newPassword != null) {
            await store.savePassword(p.id, newPassword);
          }
          log?.call('Authenticated as ${p.user}@${p.host}');
          return client;
        } on SSHAuthFailError {
          try {
            await client.close();
          } catch (_) {}
          if (!passwordSubmitted || attempt + 1 >= maxAttempts) rethrow;
          // Discard the stale password so the next attempt prompts again.
          storedPassword = null;
          pendingNewPassword = null;
          log?.call('Authentication failed, retrying…');
          continue;
        } catch (_) {
          try {
            await client.close();
          } catch (_) {}
          rethrow;
        }
      } catch (_) {
        if (!socketOwnedByClient) {
          try {
            await socket.close();
          } catch (_) {}
        }
        rethrow;
      }
    }
  }

  Future<List<SSHKeyPair>> _loadIdentities(SshProfile p, LogFn? log) async {
    if (p.keyId == null) return [];
    final key = store.keyById(p.keyId);
    final pem = await store.keyPem(p.keyId!);
    if (key == null || pem == null) {
      log?.call('Selected private key is missing');
      return [];
    }
    String? passphrase;
    if (SSHKeyPair.isEncryptedPem(pem)) {
      passphrase = await store.keyPassphrase(key.id);
      for (var attempt = 0; attempt < 3; attempt++) {
        if (passphrase != null) {
          try {
            return SSHKeyPair.fromPem(pem, passphrase);
          } catch (_) {}
        }
        final r = await promptSecret(
          title: 'Passphrase for key "${key.name}"',
          label: 'Passphrase',
          message: attempt > 0 ? 'Wrong passphrase, try again.' : null,
        );
        if (r == null) return [];
        passphrase = r.value;
        if (r.remember) {
          try {
            final pairs = SSHKeyPair.fromPem(pem, passphrase);
            await store.saveKey(key, pem: pem, passphrase: passphrase);
            return pairs;
          } catch (_) {}
        }
      }
      return [];
    }
    try {
      return SSHKeyPair.fromPem(pem);
    } catch (e) {
      log?.call('Cannot parse private key "${key.name}": $e');
      return [];
    }
  }
}
