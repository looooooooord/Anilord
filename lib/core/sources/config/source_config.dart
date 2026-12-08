import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Remote configuration endpoint.
///
/// The document is published as an asset of the public release channel, never
/// fetched from the source repository: the source stays private and the app
/// needs no token. `latest/download` always serves the newest release, so
/// domains can move without shipping a new APK. The app reads it at start-up
/// and again when the cached copy is old.
const String kSourceConfigUrl =
    'https://github.com/lo-oord/Anilord-Releases/releases/latest/download/sources.json';

/// The public release page, for anyone who downloads by hand.
const String kReleasesUrl =
    'https://github.com/lo-oord/Anilord-Releases/releases/latest';

final RegExp _https = RegExp(r'^https://[^\s]+$');
final RegExp _semver = RegExp(r'^\d+\.\d+\.\d+$');

/// Connection details for one catalogue, as published by the remote config.
@immutable
class SourceOverride {
  const SourceOverride({
    this.enabled = true,
    this.baseUrl,
    this.mirrors = const <String>[],
    this.headers = const <String, String>{},
    this.userAgent,
  });

  final bool enabled;
  final String? baseUrl;
  final List<String> mirrors;
  final Map<String, String> headers;
  final String? userAgent;

  static SourceOverride? parse(Object? raw) {
    if (raw is! Map) return null;
    final bool enabled = raw['enabled'] is bool ? raw['enabled'] as bool : true;

    String? text(Object? value) {
      if (value is! String) return null;
      final String trimmed = value.trim();
      if (trimmed.isEmpty || !_https.hasMatch(trimmed)) return null;
      return trimmed;
    }

    final String? baseUrl = text(raw['baseUrl']);
    final List<String> mirrors = <String>[
      for (final Object? mirror in raw['mirrors'] is List
          ? raw['mirrors'] as List<Object?>
          : const <Object?>[])
        if (text(mirror) != null) text(mirror)!,
    ].take(6).toList(growable: false);

    final Map<String, String> headers = <String, String>{};
    final Object? rawHeaders = raw['headers'];
    if (rawHeaders is Map) {
      for (final MapEntry<Object?, Object?> entry in rawHeaders.entries) {
        final String? name = entry.key is String ? (entry.key as String).trim() : null;
        final String? value =
            entry.value is String ? (entry.value as String).trim() : null;
        if (name == null || value == null) continue;
        if (name.isEmpty || name.length > 64) continue;
        if (RegExp(r'[\r\n]').hasMatch(value) || value.length > 512) continue;
        if (headers.length >= 10) break;
        headers[name] = value;
      }
    }

    final String? userAgent = raw['userAgent'] is String &&
            (raw['userAgent'] as String).trim().isNotEmpty &&
            (raw['userAgent'] as String).length <= 256
        ? (raw['userAgent'] as String).trim()
        : null;

    return SourceOverride(
      enabled: enabled,
      baseUrl: baseUrl,
      mirrors: mirrors,
      headers: Map<String, String>.unmodifiable(headers),
      userAgent: userAgent,
    );
  }
}

/// One accepted configuration document.
@immutable
class SourceConfig {
  const SourceConfig({
    this.version = 0,
    this.minAppVersion,
    this.latestAppVersion,
    this.releaseUrl,
    this.sources = const <String, SourceOverride>{},
  });

  final int version;
  final String? minAppVersion;
  final String? latestAppVersion;
  final String? releaseUrl;
  final Map<String, SourceOverride> sources;

  /// The configuration compiled into the app; it mirrors the shipped sources
  /// and is used until a remote document has been accepted.
  static const SourceConfig bundled = SourceConfig(
    version: 1,
    sources: <String, SourceOverride>{
      'catalogue': SourceOverride(),
      'cartoon-sp': SourceOverride(baseUrl: 'https://cartoony.net'),
      'cartoon-tg': SourceOverride(baseUrl: 'https://cartoony.net'),
    },
  );

  bool isEnabled(String id) => sources[id]?.enabled ?? true;

  SourceOverride? overrideFor(String id) => sources[id];

  /// Strict parse: unknown fields are ignored, invalid values are dropped and
  /// any structural problem rejects the whole document.
  static SourceConfig? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final Object? decoded;
    try {
      decoded = _decode(raw);
    } on Object {
      return null;
    }
    if (decoded is! Map) return null;
    final Map<Object?, Object?> map = decoded;

    final Object? version = map['version'];
    final int? parsedVersion = version is int
        ? version
        : (version is num ? version.toInt() : null);
    if (parsedVersion == null || parsedVersion < 1) return null;

    String? appVersion(Object? value) {
      if (value is! String) return null;
      final String trimmed = value.trim();
      return _semver.hasMatch(trimmed) ? trimmed : null;
    }

    final Object? rawSources = map['sources'];
    if (rawSources is! Map) return null;

    final Map<String, SourceOverride> sources = <String, SourceOverride>{};
    for (final MapEntry<Object?, Object?> entry in rawSources.entries) {
      final Object? key = entry.key;
      if (key is! String || key.trim().isEmpty || key.length > 40) continue;
      final SourceOverride? override = SourceOverride.parse(entry.value);
      if (override == null) continue;
      sources[key.trim()] = override;
    }
    if (sources.isEmpty) return null;

    final String? release = map['releaseUrl'] is String
        ? (map['releaseUrl'] as String).trim()
        : null;

    return SourceConfig(
      version: parsedVersion,
      minAppVersion: appVersion(map['minAppVersion']),
      latestAppVersion: appVersion(map['latestAppVersion']),
      releaseUrl: release != null && _https.hasMatch(release) ? release : null,
      sources: Map<String, SourceOverride>.unmodifiable(sources),
    );
  }

  static Object? _decode(String raw) => jsonDecode(raw);
}
