import 'dart:typed_data';

abstract interface class InstallationKeyStore {
  Future<Uint8List> loadOrCreateKey();
}

abstract interface class ContentPackRepository {
  Future<void> openEncryptedPack(String path);
  Future<bool> verifyPackSignature();
  Future<void> close();
}

class ContentSecurityProfile {
  static const encryption = 'AES-256-GCM';
  static const signature = 'Ed25519';
  static const packVersion = 1;
}
