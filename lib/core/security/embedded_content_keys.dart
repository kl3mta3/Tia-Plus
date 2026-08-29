abstract final class EmbeddedContentKeys {
  static const downloadAuthentication = String.fromEnvironment(
    'TIA_DOWNLOAD_AUTH_KEY',
  );

  static const packEncryption = String.fromEnvironment(
    'TIA_PACK_ENCRYPTION_KEY',
  );

  // Base64-encoded PEM. The public key is safe to include in the app; the
  // corresponding private signing key must never be passed to Flutter.
  static const signingPublicKey = String.fromEnvironment(
    'TIA_SIGNING_PUBLIC_KEY',
  );
}
