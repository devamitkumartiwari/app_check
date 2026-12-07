import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../../core/result.dart';

/// Verifies signed update rules.
///
/// A signed config is a JSON envelope:
/// ```json
/// { "payload": "<base64 of the UTF-8 config JSON>", "signature": "<base64 Ed25519 signature of the payload bytes>" }
/// ```
/// Sign on your server with the private key; ship only [publicKeyBase64] in the app.
/// When a verifier is configured, unsigned or tampered configs are rejected.
final class RulesSignatureVerifier {
  const RulesSignatureVerifier({required this.publicKeyBase64});

  /// 32-byte Ed25519 public key, base64.
  final String publicKeyBase64;

  /// Returns the verified, decoded payload (a JSON string) or a [ParseFailure].
  Future<AppCheckResult<String>> verifyEnvelope(Object? decoded) async {
    if (decoded is! Map || decoded['payload'] is! String || decoded['signature'] is! String) {
      return const AppCheckError(ParseFailure('Config is not signed (expected {"payload","signature"})'));
    }
    try {
      final payloadBytes = base64.decode(decoded['payload'] as String);
      final signatureBytes = base64.decode(decoded['signature'] as String);
      final publicKey = SimplePublicKey(base64.decode(publicKeyBase64), type: KeyPairType.ed25519);
      final ok = await Ed25519().verify(payloadBytes, signature: Signature(signatureBytes, publicKey: publicKey));
      if (!ok) return const AppCheckError(ParseFailure('Config signature is invalid'));
      return AppCheckSuccess(utf8.decode(payloadBytes));
    } on Object catch (e, st) {
      return AppCheckError(ParseFailure('Config signature could not be checked', cause: e, stackTrace: st));
    }
  }
}
