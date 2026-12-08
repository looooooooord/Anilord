import 'dart:ffi';

import 'package:flutter/foundation.dart';

/// The release notes of one version, split into what is new and what was
/// fixed, per language.
@immutable
class UpdateNotes {
  const UpdateNotes({
    this.additions = const <String>[],
    this.fixes = const <String>[],
  });

  final List<String> additions;
  final List<String> fixes;

  bool get isEmpty => additions.isEmpty && fixes.isEmpty;

  static const UpdateNotes empty = UpdateNotes();

  static UpdateNotes parse(Object? raw) {
    if (raw is! Map) return empty;

    List<String> lines(Object? value) => <String>[
      for (final Object? line in value is List ? value : const <Object?>[])
        if (line is String && line.trim().isNotEmpty) line.trim(),
    ].take(40).toList(growable: false);

    return UpdateNotes(
      additions: lines(raw['additions']),
      fixes: lines(raw['fixes']),
    );
  }
}

/// One downloadable package of a release.
@immutable
class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.url,
    required this.size,
    required this.sha256,
  });

  /// The file name the package is published under.
  final String name;

  /// An absolute `https://` download link.
  final String url;

  /// The size in bytes, or 0 when the publisher did not state it.
  final int size;

  /// The lowercase SHA-256 hex digest, or empty when it is not published.
  final String sha256;

  static UpdateAsset? parse(String abi, Object? raw) {
    if (raw is! Map) return null;
    final String name = raw['name']?.toString().trim() ?? '';
    final String url = raw['url']?.toString().trim() ?? '';
    if (name.isEmpty || !url.startsWith('https://')) return null;
    final int declared = int.tryParse(raw['size']?.toString().trim() ?? '') ?? 0;
    final String digest = (raw['sha256']?.toString() ?? '').trim().toLowerCase();
    return UpdateAsset(
      name: name,
      url: url,
      size: declared < 0 ? 0 : declared,
      sha256: RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ? digest : '',
    );
  }
}

/// The published `update.json`: the version, its notes and one package per
/// architecture.
@immutable
class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.versionCode,
    required this.notes,
    required this.assets,
    this.publishedAt,
  });

  /// The architecture keys the manifest understands, in preference order.
  static const List<String> architectures = <String>[
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'universal',
  ];

  final String version;
  final int versionCode;
  final Map<String, UpdateNotes> notes;
  final Map<String, UpdateAsset> assets;
  final DateTime? publishedAt;

  UpdateNotes notesFor(String languageCode) =>
      notes[languageCode] ??
      notes['en'] ??
      (notes.isEmpty ? UpdateNotes.empty : notes.values.first);

  /// The key of the architecture this device runs, or null when it is unknown.
  static String? get deviceArchitecture {
    try {
      final Abi abi = Abi.current();
      if (abi == Abi.androidArm64) return 'arm64-v8a';
      if (abi == Abi.androidArm) return 'armeabi-v7a';
    } on Object {
      // `Abi.current()` is unsupported on a platform without a native ABI.
    }
    return null;
  }

  /// The package built for this device, falling back to the universal one.
  UpdateAsset? get deviceAsset {
    final String? exact = deviceArchitecture;
    if (exact != null) {
      final UpdateAsset? match = assets[exact];
      if (match != null) return match;
    }
    final UpdateAsset? universal = assets['universal'];
    if (universal != null) return universal;
    if (assets.length == 1) return assets.values.first;
    return null;
  }

  /// Whether this manifest is later than the installed build. The build number
  /// decides first, so every package of one release is interchangeable; the
  /// version name breaks a tie when a build number was not published.
  bool isNewerThan({required String version, required int versionCode}) {
    if (this.versionCode != versionCode) {
      return this.versionCode > versionCode;
    }
    return _compareNames(this.version, version) > 0;
  }

  static int _compareNames(String a, String b) {
    final List<int> left = _parts(a);
    final List<int> right = _parts(b);
    final int length = left.length > right.length ? left.length : right.length;
    for (int index = 0; index < length; index++) {
      final int l = index < left.length ? left[index] : 0;
      final int r = index < right.length ? right[index] : 0;
      if (l != r) return l.compareTo(r);
    }
    return 0;
  }

  static List<int> _parts(String version) => <int>[
    for (final String part in version.trim().split('.'))
      int.tryParse(RegExp(r'^\d+').stringMatch(part) ?? '') ?? 0,
  ];

  static UpdateManifest? tryParse(Object? raw) {
    if (raw is! Map) return null;

    final String version = (raw['version']?.toString() ?? '').trim();
    final int? versionCode = int.tryParse(
      (raw['versionCode']?.toString() ?? '').trim(),
    );
    if (version.isEmpty || versionCode == null || versionCode < 1) return null;

    final Map<String, UpdateNotes> notes = <String, UpdateNotes>{};
    final Object? rawNotes = raw['notes'];
    if (rawNotes is Map) {
      for (final MapEntry<Object?, Object?> entry in rawNotes.entries) {
        final Object? key = entry.key;
        if (key is! String || key.trim().isEmpty) continue;
        notes[key.trim().toLowerCase()] = UpdateNotes.parse(entry.value);
      }
    }

    final Map<String, UpdateAsset> assets = <String, UpdateAsset>{};
    final Object? rawApks = raw['apks'];
    if (rawApks is Map) {
      for (final MapEntry<Object?, Object?> entry in rawApks.entries) {
        final String key = (entry.key?.toString() ?? '').trim().toLowerCase();
        if (key.isEmpty) continue;
        final UpdateAsset? asset = UpdateAsset.parse(key, entry.value);
        if (asset != null) assets[key] = asset;
      }
    }
    if (assets.isEmpty) return null;

    return UpdateManifest(
      version: version,
      versionCode: versionCode,
      notes: Map<String, UpdateNotes>.unmodifiable(notes),
      assets: Map<String, UpdateAsset>.unmodifiable(assets),
      publishedAt: DateTime.tryParse(raw['publishedAt']?.toString() ?? ''),
    );
  }
}
