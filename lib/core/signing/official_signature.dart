import 'dart:convert';
import 'dart:developer' as developer;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:anilord/core/signing/official_signature.g.dart';

/// Tells an official copy of the app from a copy signed with another key.
///
/// The native side reads the certificate that signed the installed package.
/// This side compares its fingerprint with the one the release build wrote
/// from the real keystore.
abstract final class OfficialSignature {
  /// The channel the Android host answers on.
  static const MethodChannel channel = MethodChannel('com.anilord.app/signing');

  /// True when this copy carries the official signature.
  ///
  /// Debug builds skip the check. A certificate that cannot be read is logged
  /// and never counts as trusted.
  static Future<bool> isTrusted({MethodChannel? methodChannel}) async {
    if (kDebugMode) return true;
    if (kOfficialSignatureDigest.isEmpty) return false;

    final String? fingerprint;
    try {
      fingerprint = await (methodChannel ?? channel)
          .invokeMethod<String>('certificateSha256');
    } on Object catch (error, stack) {
      developer.log(
        'Could not read the signing certificate',
        name: 'signing',
        error: error,
        stackTrace: stack,
      );
      return false;
    }
    if (fingerprint == null || fingerprint.trim().isEmpty) {
      developer.log('The signing certificate came back empty', name: 'signing');
      return false;
    }
    return matchesDigest(fingerprint, kOfficialSignatureDigest);
  }

  /// True when [fingerprint] hashes to [digest].
  ///
  /// Colons, spaces and letter case do not matter: both sides are reduced to
  /// lower-case hex first. The comparison takes the same time for every input.
  static bool matchesDigest(String fingerprint, List<int> digest) {
    if (digest.isEmpty) return false;
    final String normalized = normalize(fingerprint);
    if (normalized.length != 64) return false;
    final List<int> actual = sha256.convert(ascii.encode(normalized)).bytes;
    if (actual.length != digest.length) return false;
    var difference = 0;
    for (var index = 0; index < actual.length; index++) {
      difference |= actual[index] ^ digest[index];
    }
    return difference == 0;
  }

  /// The fingerprint as 64 lower-case hex characters, or an empty string.
  static String normalize(String fingerprint) =>
      fingerprint.toLowerCase().replaceAll(RegExp('[^0-9a-f]'), '');

  /// The digest a release build stores for [fingerprint].
  static List<int> digestOf(String fingerprint) =>
      sha256.convert(ascii.encode(normalize(fingerprint))).bytes;
}
