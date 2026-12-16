import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/backup_keys.dart';

void main() {
  test('encrypts and decrypts a key payload', () {
    final payload = {
      'keys': [
        {
          'meta': {'id': 'k1', 'name': 'key'},
          'pem': '-----BEGIN-----',
          'passphrase': 'x',
        },
      ],
    };
    final blob = BackupKeys.encrypt(payload, 'correct horse battery');
    expect(BackupKeys.decrypt(blob, 'correct horse battery'), payload);
  });

  test('wrong passphrase fails authentication', () {
    final blob = BackupKeys.encrypt({'a': 1}, 'right-pass');
    expect(() => BackupKeys.decrypt(blob, 'wrong-pass'), throwsA(anything));
  });

  test('roundtrips with an empty passphrase', () {
    final payload = {'keys': <dynamic>[], 'note': 'no passphrase'};
    final blob = BackupKeys.encrypt(payload, '');
    expect(BackupKeys.decrypt(blob, ''), payload);
  });

  test('tampered ciphertext fails authentication', () {
    final blob = BackupKeys.encrypt({'secret': 'value'}, 'pass');
    final data = base64.decode(blob['data'] as String);
    data[0] ^= 0x01;
    final tampered = Map<String, dynamic>.from(blob)
      ..['data'] = base64.encode(data);
    expect(() => BackupKeys.decrypt(tampered, 'pass'), throwsA(anything));
  });

  test('tampered salt fails authentication', () {
    final blob = BackupKeys.encrypt({'secret': 'value'}, 'pass');
    final salt = base64.decode(blob['salt'] as String);
    salt[0] ^= 0x01;
    final tampered = Map<String, dynamic>.from(blob)
      ..['salt'] = base64.encode(salt);
    expect(() => BackupKeys.decrypt(tampered, 'pass'), throwsA(anything));
  });

  test('fresh salt and nonce produce different ciphertext', () {
    final first = BackupKeys.encrypt({'a': 1}, 'pass');
    final second = BackupKeys.encrypt({'a': 1}, 'pass');
    expect(first['salt'], isNot(second['salt']));
    expect(first['nonce'], isNot(second['nonce']));
    expect(first['data'], isNot(second['data']));
    expect(BackupKeys.decrypt(second, 'pass'), {'a': 1});
  });

  test('records its kdf and cipher parameters', () {
    final blob = BackupKeys.encrypt({'a': 1}, 'pass');
    expect(blob['kdf'], 'pbkdf2-hmac-sha256');
    expect(blob['cipher'], 'aes-256-gcm');
    expect(blob['iterations'], BackupKeys.iterations);
  });
}
