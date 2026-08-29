import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class DownloadRequestAuthenticator {
  DownloadRequestAuthenticator({
    required String encodedKey,
    DateTime Function()? clock,
  }) : _key = _decodeKey(encodedKey),
       _clock = clock ?? DateTime.now;

  static const timestampHeader = 'X-Tia-Time';
  static const signatureHeader = 'X-Tia-Signature';

  final Uint8List _key;
  final DateTime Function() _clock;

  Map<String, String> headersFor(String method, Uri uri) {
    final timestamp = (_clock().toUtc().millisecondsSinceEpoch ~/ 1000)
        .toString();
    final canonicalRequest = [
      method.toUpperCase(),
      uri.path.isEmpty ? '/' : uri.path,
      timestamp,
    ].join('\n');
    final signature = Hmac(sha256, _key).convert(utf8.encode(canonicalRequest));

    return {
      timestampHeader: timestamp,
      signatureHeader: base64Encode(signature.bytes),
    };
  }

  static Uint8List _decodeKey(String encodedKey) {
    final Uint8List key;
    try {
      key = base64Decode(encodedKey.trim());
    } on FormatException {
      throw ArgumentError.value(
        encodedKey,
        'encodedKey',
        'The download authentication key must be valid Base64.',
      );
    }
    if (key.length != 32) {
      throw ArgumentError.value(
        encodedKey,
        'encodedKey',
        'The download authentication key must decode to 32 bytes.',
      );
    }
    return key;
  }
}
