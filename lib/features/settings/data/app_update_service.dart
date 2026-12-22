import 'dart:ffi';

import 'package:dio/dio.dart';

class AppAsset {
  const AppAsset({required this.name, required this.url, this.size = 0});

  final String name;
  final String url;
  final int size;
}

/// One published release of Anilord, as read from the repository.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    required this.assets,
    this.pageUrl = '',
  });

  final String version;
  final String notes;
  final List<AppAsset> assets;

  /// The release page on the repository.
  final String pageUrl;

  /// The short lines of the release notes: the first few that fit one card.
  List<String> get highlights {
    final List<String> lines = <String>[];
    for (final String raw in notes.split(RegExp(r'\r?\n'))) {
      final String line = raw
          .replaceFirst(RegExp(r'^\s*[-*•#]+\s*'), '')
          .replaceAll(RegExp(r'[*_`]'), '')
          .trim();
      if (line.isEmpty || line.length > 120) continue;
      if (lines.contains(line)) continue;
      lines.add(line);
      if (lines.length == 4) break;
    }
    return lines;
  }

  /// The APK published for this device, if the release has one.
  AppAsset? apkAsset() {
    final String? url = AppUpdateService.apkUrl(this);
    if (url == null) return null;
    for (final AppAsset asset in assets) {
      if (asset.url == url) return asset;
    }
    return null;
  }

  static AppRelease? fromJson(Map<String, dynamic> json) {
    final String tag = json['tag_name']?.toString() ?? '';
    final String version = tag.startsWith('v') ? tag.substring(1) : tag;
    if (version.isEmpty) return null;
    final List<Object?> rawAssets =
        json['assets'] as List<Object?>? ?? const <Object?>[];
    return AppRelease(
      version: version,
      notes: json['body']?.toString() ?? '',
      pageUrl: json['html_url']?.toString() ?? '',
      assets: <AppAsset>[
        for (final Object? asset in rawAssets)
          if (asset is Map)
            AppAsset(
              name: asset['name']?.toString() ?? '',
              url: asset['browser_download_url']?.toString() ?? '',
              size: (asset['size'] as num?)?.toInt() ?? 0,
            ),
      ],
    );
  }
}

/// Reads the latest GitHub release of the app and chooses the APK that fits
/// the device.
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  /// The repository that publishes the releases.
  static const String owner = 'looooooooord';
  static const String repository = 'Anilord';

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://api.github.com',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: const <String, String>{'Accept': 'application/vnd.github+json'},
    ),
  );

  Future<AppRelease?> latestRelease() =>
      _get('/repos/$owner/$repository/releases/latest');

  Future<AppRelease?> releaseForVersion(String version) =>
      _get('/repos/$owner/$repository/releases/tags/v$version');

  Future<AppRelease?> _get(String path) async {
    try {
      final Response<Object?> response = await _dio.get<Object?>(path);
      final Object? data = response.data;
      if (data is! Map) return null;
      return AppRelease.fromJson(data.cast<String, dynamic>());
    } on Object {
      return null;
    }
  }

  /// Whether [candidate] is a later version than [current].
  static bool isNewer(String candidate, String current) {
    final List<int> next = _parts(candidate);
    final List<int> now = _parts(current);
    final int length = next.length > now.length ? next.length : now.length;
    for (int index = 0; index < length; index++) {
      final int a = index < next.length ? next[index] : 0;
      final int b = index < now.length ? now[index] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  static List<int> _parts(String version) {
    final String cleaned = version.trim().replaceFirst(RegExp(r'^v'), '');
    return <int>[
      for (final String part in cleaned.split('.'))
        int.tryParse(RegExp(r'^\d+').stringMatch(part) ?? '') ?? 0,
    ];
  }

  /// The APK built for this device's ABI, falling back to the universal one.
  static String? apkUrl(AppRelease release) {
    if (release.assets.isEmpty) return null;

    String marker;
    try {
      marker = switch (Abi.current()) {
        Abi.androidArm64 => 'arm64-v8a',
        Abi.androidArm => 'armeabi-v7a',
        _ => 'universal',
      };
    } on Object {
      marker = 'universal';
    }

    String? universal;
    String? firstApk;
    for (final AppAsset asset in release.assets) {
      final String name = asset.name.toLowerCase();
      if (!name.endsWith('.apk') || asset.url.isEmpty) continue;
      firstApk ??= asset.url;
      if (name.contains(marker)) return asset.url;
      if (name.contains('universal')) universal ??= asset.url;
    }
    return universal ?? firstApk;
  }
}
