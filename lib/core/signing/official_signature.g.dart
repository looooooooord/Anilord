/// The official signing certificate, written by the release build from the
/// keystore. The value is the SHA-256 of the certificate fingerprint, never
/// the fingerprint itself, so the key cannot be read out of the binary.
///
/// An empty list means the build had no key: every release copy is then
/// treated as unofficial, and the app shows the block screen.
const List<int> kOfficialSignatureDigest = <int>[];
