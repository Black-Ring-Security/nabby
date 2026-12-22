import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:dartssh2/dartssh2.dart';

import '../models/profile.dart';
import '../ui/dialogs.dart';
import 'store.dart';

typedef LogFn = void Function(String line);

// Parsing encrypted private keys is expensive. Keep it off the UI isolate.
Future<List<SSHKeyPair>> _parseKey(String pem, String? passphrase) =>
    Isolate.run(() => SSHKeyPair.fromPem(pem, passphrase));

/// Never substitute a stored password for an OTP or a password change prompt.
bool isPasswordPrompt(String prompt) =>
    RegExp(r'^password\s*:?$', caseSensitive: false).hasMatch(prompt.trim());

/// Builds an authenticated [SSHClient] for a profile: jump hosts, host key
/// verification, key/password/keyboard-interactive auth.
class SshConnector {
  SshConnector(this.store);

  final Store store;

  Future<List<SSHClient>> connect(
    SshProfile profile, {
    LogFn? log,
    void Function(String banner)? onBanner,
  }) async {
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
        log?.call(
          via == null
              ? 'Connecting to ${p.host}:${p.port}…'
              : 'Connecting to ${p.host}:${p.port} via ${chain[clients.length - 1].displayName}…',
        );
        clients.add(
          await _connectOne(p, via: via, log: log, onBanner: onBanner),
        );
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

  Future<SSHClient> _connectOne(
    SshProfile p, {
    SSHClient? via,
    LogFn? log,
    void Function(String)? onBanner,
  }) async {
    final timeout = Duration(
      seconds: p.readyTimeout <= 0 ? 20 : p.readyTimeout,
    );
    final identities = <SSHIdentity>[];
    if (p.auth == AuthType.auto || p.auth == AuthType.publicKey) {
      identities.addAll(await _loadIdentities(p, log));
    }
    if (p.auth == AuthType.publicKey && identities.isEmpty) {
      throw SSHAuthAbortError('No usable private key');
    }
    final allowPassword =
        p.auth == AuthType.auto || p.auth == AuthType.password;
    final allowInteractive =
        p.auth == AuthType.auto || p.auth == AuthType.keyboardInteractive;
    String? storedPassword = p.auth == AuthType.publicKey
        ? null
        : await store.connectionPassword(p);
    var rememberPassword = storedPassword != null;
    final hostPort = '${p.host}:${p.port}';
    final verifiedHostKeys = <String, bool>{};

    // dartssh2 marks the password method exhausted after one failure, and the
    // failed client owns (and closes) its socket, so a retry reconnects.
    const maxAttempts = 3;
    for (var attempt = 0; ; attempt++) {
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
              try {
                await store.setKnownHost(hostPort, type, fp);
              } catch (_) {
                // The user accepted this connection. A failed write must
                // cause a fresh verification on the next connection.
                final strings = dialogStrings;
                if (strings != null) toast(strings.hostKeySaveFailed);
              }
            }
            if (decision == HostKeyDecision.reject) {
              log?.call('Host key rejected');
            }
            return verifiedHostKeys[value] = decision != HostKeyDecision.reject;
          },
          onUserauthBanner: onBanner,
          onPasswordRequest: !allowPassword
              ? null
              : () async {
                  passwordTries++;
                  if (storedPassword != null && passwordTries == 1) {
                    passwordSubmitted = true;
                    return storedPassword;
                  }
                  if (passwordTries > 3) return null;
                  final strings = dialogStrings;
                  if (strings == null) return null;
                  final r = await promptSecret(
                    title: strings.passwordForHost(p.address),
                    message: attempt > 0 || passwordTries > 1
                        ? strings.authenticationRetry
                        : null,
                  );
                  if (r == null || r.value.isEmpty) return null;
                  passwordSubmitted = true;
                  // A failed attempt must not replace a saved credential.
                  rememberPassword = r.remember;
                  pendingNewPassword = r.remember ? r.value : null;
                  return r.value;
                },
          onChangePasswordRequest: !allowPassword
              ? null
              : (prompt) async {
                  final response = await promptPasswordChange(prompt);
                  if (response == null) return null;
                  storedPassword = response.newPassword;
                  pendingNewPassword = rememberPassword
                      ? response.newPassword
                      : null;
                  return response;
                },
          onUserInfoRequest: !allowInteractive
              ? null
              : (request) async {
                  // Bound a server that keeps asking for more rounds.
                  if (++keyboardRounds > 3) return null;
                  // Answer a single hidden "Password:" prompt with the stored password once.
                  if (request.prompts.length == 1 &&
                      !request.prompts.first.echo &&
                      isPasswordPrompt(request.prompts.first.promptText) &&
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
            await _remember(() => store.savePassword(p, newPassword));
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

  Future<void> _remember(Future<void> Function() save) async {
    try {
      await save();
    } catch (_) {
      // Failing to store a preference must not take down a valid session.
      final strings = dialogStrings;
      if (strings != null) toast(strings.credentialNotSaved);
    }
  }

  Future<List<SSHKeyPair>> _loadIdentities(SshProfile p, LogFn? log) async {
    final id = p.keyId;
    if (id == null) return [];
    final key = store.keyById(id);
    final pem = await store.keyPem(id);
    if (key == null || pem == null) {
      log?.call('Selected private key is missing');
      return [];
    }

    try {
      if (!SSHKeyPair.isEncryptedPem(pem)) {
        return await _parseKey(pem, null);
      }
    } catch (_) {
      log?.call('Cannot parse the selected private key');
      return [];
    }

    final saved = await store.keyPassphrase(id);
    if (saved != null) {
      try {
        return await _parseKey(pem, saved);
      } catch (_) {
        // Offer a fresh prompt when the remembered passphrase is out of date.
      }
    }
    for (var attempt = 0; attempt < 3; attempt++) {
      final strings = dialogStrings;
      if (strings == null) return [];
      final input = await promptSecret(
        title: strings.passphraseForKey(key.name),
        label: strings.passphrase,
        message: attempt > 0 || saved != null
            ? strings.wrongKeyPassphrase
            : null,
      );
      if (input == null) throw SSHAuthAbortError('Passphrase prompt cancelled');
      final List<SSHKeyPair> pairs;
      try {
        pairs = await _parseKey(pem, input.value);
      } catch (_) {
        continue;
      }
      if (input.remember) {
        await _remember(
          () => store.rememberKeyPassphrase(id, pem, input.value),
        );
      }
      return pairs;
    }
    log?.call('Cannot unlock the selected private key');
    return [];
  }
}
