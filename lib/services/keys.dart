import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/ed25519.dart' as ed25519;

class GeneratedKey {
  GeneratedKey(this.pem, this.publicLine);
  final String pem;
  final String publicLine;
}

class KeyTools {
  /// OpenSSH comments can differ even when the public key is identical.
  static String publicIdentity(String publicLine) {
    final parts = publicLine.trim().split(RegExp(r'\s+'));
    return parts.length >= 2 ? '${parts[0]} ${parts[1]}' : publicLine.trim();
  }

  /// The OpenSSH SHA256 fingerprint covers the decoded public key blob only.
  static String? fingerprint(String publicLine) {
    final parts = publicLine.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return null;
    try {
      final digest = sha256.convert(base64.decode(parts[1]));
      return 'SHA256:${base64.encode(digest.bytes).replaceAll('=', '')}';
    } on FormatException {
      return null;
    }
  }

  /// Generates a new Ed25519 key pair in OpenSSH format.
  static GeneratedKey generateEd25519(String comment, {String? passphrase}) {
    final signing = ed25519.SigningKey.generate();
    final pair = OpenSSHEd25519KeyPair(
      Uint8List.fromList(signing.verifyKey.asTypedList),
      Uint8List.fromList(signing.asTypedList),
      comment,
    );
    final pem = pair.toPem(passphrase: passphrase);
    return GeneratedKey(pem, publicLine(pair, comment));
  }

  static String publicLine(SSHKeyPair pair, [String comment = '']) {
    final blob = base64.encode(pair.toPublicKey().encode());
    return '${pair.type} $blob${comment.isNotEmpty ? ' $comment' : ''}';
  }

  /// Validates a private key and returns its public `authorized_keys` line.
  /// Throws if the key cannot be parsed or the passphrase is wrong.
  static String validate(
    String pem, {
    String? passphrase,
    String comment = '',
  }) {
    final pairs = SSHKeyPair.fromPem(pem.trim(), passphrase);
    if (pairs.isEmpty) throw const FormatException('No key found');
    return publicLine(pairs.first, comment);
  }

  static bool isEncrypted(String pem) {
    try {
      return SSHKeyPair.isEncryptedPem(pem.trim());
    } catch (_) {
      return false;
    }
  }
}
