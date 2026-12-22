import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Passphrase-based encryption for private keys inside backups.
///
/// The payload is encrypted with AES-256-GCM using a key derived from the
/// passphrase with PBKDF2-HMAC-SHA256. A wrong passphrase fails authentication
/// instead of producing garbage.
class BackupKeys {
  BackupKeys._();

  static const iterations = 100000;

  static Uint8List _random(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List _derive(String passphrase, Uint8List salt) {
    final kdf = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, iterations, 32));
    return kdf.process(Uint8List.fromList(utf8.encode(passphrase)));
  }

  static Map<String, dynamic> encrypt(Map<String, dynamic> payload, String passphrase) {
    final salt = _random(16);
    final nonce = _random(12);
    final gcm = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(_derive(passphrase, salt)), 128, nonce, Uint8List(0)));
    final cipher = gcm.process(
      Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
    return {
      'kdf': 'pbkdf2-hmac-sha256',
      'cipher': 'aes-256-gcm',
      'iterations': iterations,
      'salt': base64.encode(salt),
      'nonce': base64.encode(nonce),
      'data': base64.encode(cipher),
    };
  }

  static Map<String, dynamic> decrypt(Map<String, dynamic> blob, String passphrase) {
    if (blob['kdf'] != 'pbkdf2-hmac-sha256' ||
        blob['cipher'] != 'aes-256-gcm' ||
        blob['iterations'] != iterations) {
      throw const FormatException('Unsupported key backup format');
    }
    final salt = base64.decode('${blob['salt']}');
    final nonce = base64.decode('${blob['nonce']}');
    final data = base64.decode('${blob['data']}');
    if (salt.length != 16 || nonce.length != 12 || data.length < 16) {
      throw const FormatException('Incomplete key backup');
    }
    final gcm = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(_derive(passphrase, salt)), 128, nonce, Uint8List(0)));
    final plain = gcm.process(data);
    return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
  }
}
