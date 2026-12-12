import 'errors.dart';

/// Kind of an EZCON Geo API key, judged by its prefix only.
///
/// The SDK does not verify the checksum: the server does. See
/// `docs/KEYS.md` section 6 for the format.
enum EzconKeyKind {
  /// `ezg_pk_…`: publishable key, meant for apps and web pages.
  publishable,

  /// `ezg_sk_…`: secret key, for servers only. Rejected by this SDK.
  secret,

  /// Any other string. Sent as is; the server decides.
  unknown;

  /// Classifies [apiKey] by prefix.
  static EzconKeyKind of(String apiKey) {
    if (apiKey.startsWith('ezg_pk_')) return publishable;
    if (apiKey.startsWith('ezg_sk_')) return secret;
    return unknown;
  }
}

final _unsafeKeyChars = RegExp(r'[^\x21-\x7E]');

/// Throws an [EzconGeoException] if [apiKey] must not be used by a mobile
/// SDK: empty (`missing_key`), a secret key or containing whitespace or
/// non-ASCII characters (`invalid_key`). Nothing is sent to the network.
void checkMobileApiKey(String apiKey) {
  if (apiKey.isEmpty) {
    throw const EzconGeoException(
      code: EzconErrorCode.missingKey,
      message: 'The API key is empty.',
    );
  }
  if (EzconKeyKind.of(apiKey) == EzconKeyKind.secret) {
    throw const EzconGeoException(
      code: EzconErrorCode.invalidKey,
      message:
          'Secret keys (ezg_sk_…) must never be shipped in an app. Use a '
          'publishable key (ezg_pk_…) fetched from your own server at startup.',
    );
  }
  if (_unsafeKeyChars.hasMatch(apiKey)) {
    throw const EzconGeoException(
      code: EzconErrorCode.invalidKey,
      message: 'The API key contains whitespace or non-ASCII characters.',
    );
  }
}
