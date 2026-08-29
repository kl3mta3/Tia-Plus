import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class TiaPackException implements Exception {
  const TiaPackException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract final class TiaPackDecryptor {
  static final Uint8List _magic = Uint8List.fromList(ascii.encode('TIAPACK1'));

  static const _nonceLength = 12;
  static const _tagLength = 16;
  static const _headerLength = 8 + _nonceLength + _tagLength;

  static Future<Uint8List> decrypt(
    Uint8List encryptedPack,
    String encodedKey,
  ) async {
    if (encryptedPack.length <= _headerLength) {
      throw const TiaPackException('The encrypted content pack is truncated.');
    }
    for (var index = 0; index < _magic.length; index++) {
      if (encryptedPack[index] != _magic[index]) {
        throw const TiaPackException(
          'The download is not a supported Tia+ content pack.',
        );
      }
    }

    final keyBytes = _decodeKey(encodedKey);
    final nonce = Uint8List.fromList(
      encryptedPack.sublist(8, 8 + _nonceLength),
    );
    final tag = Uint8List.fromList(
      encryptedPack.sublist(8 + _nonceLength, _headerLength),
    );
    final ciphertext = Uint8List.fromList(encryptedPack.sublist(_headerLength));

    try {
      final cleartext = await AesGcm.with256bits().decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(tag)),
        secretKey: SecretKey(keyBytes),
        aad: _magic,
      );
      return Uint8List.fromList(cleartext);
    } on SecretBoxAuthenticationError {
      throw const TiaPackException(
        'The content pack could not be authenticated or decrypted.',
      );
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
      nonce.fillRange(0, nonce.length, 0);
      tag.fillRange(0, tag.length, 0);
      ciphertext.fillRange(0, ciphertext.length, 0);
    }
  }

  static Uint8List _decodeKey(String encodedKey) {
    if (encodedKey.trim().isEmpty) {
      throw const TiaPackException(
        'This app build is missing its content pack decryption key.',
      );
    }

    final Uint8List key;
    try {
      key = base64Decode(encodedKey.trim());
    } on FormatException {
      throw const TiaPackException(
        'The embedded content pack decryption key is invalid.',
      );
    }
    if (key.length != 32) {
      key.fillRange(0, key.length, 0);
      throw const TiaPackException(
        'The embedded content pack decryption key has the wrong length.',
      );
    }
    return key;
  }
}
