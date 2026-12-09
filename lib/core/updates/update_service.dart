import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/updates/update_manifest.dart';

/// Where the published update manifest lives. `latest/download` always serves
/// the newest published release, so the app needs no API token and no version
/// in the link.
const String kUpdateManifestUrl =
    'https://github.com/lo-oord/Anilord-Releases/releases/latest/download/update.json';

/// The human-readable release page, for anyone who prefers to download by
/// hand.
const String kReleasesPageUrl =
    'https://github.com/lo-oord/Anilord-Releases/releases/latest';

/// How long a launch or resume check trusts its last answer. It is short so a
/// release published while the app is installed still shows up the same day;
/// the About row bypasses it and asks at once.
const Duration kUpdateCheckInterval = Duration(minutes: 30);

/// What one check found.
enum UpdateCheckStatus { available, upToDate, skipped, failed }

/// A manifest newer than the installed build, with the package for this
/// device already chosen.
class UpdateCheck {
  const UpdateCheck({required this.manifest, required this.asset});

  final UpdateManifest manifest;
  final UpdateAsset asset;
}

/// The answer of one check, so the caller can tell "up to date" from "could
/// not reach the release server".
class UpdateCheckResult {
  const UpdateCheckResult(this.status, {this.check});

  final UpdateCheckStatus status;
  final UpdateCheck? check;

  bool get hasUpdate => status == UpdateCheckStatus.available && check != null;
}

/// Reads the published manifest and answers whether a newer build exists.
///
/// Nothing here is required for the app to run: every failure is a quiet
/// "unknown", never an error the interface has to show.
class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      followRedirects: true,
      maxRedirects: 8,
      responseType: ResponseType.plain,
      headers: const <String, String>{'Accept': 'application/json'},
    ),
  );

  /// Fetches `update.json`; null when it cannot be read or does not parse.
  Future<UpdateManifest?> fetchManifest() async {
    try {
      final Response<String> response = await _dio.get<String>(
        kUpdateManifestUrl,
        queryParameters: <String, String>{
          // GitHub's CDN caches the asset; a timestamp keeps the check honest.
          't': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      final String? body = response.data;
      if (response.statusCode != 200 || body == null) return null;
      return UpdateManifest.tryParse(jsonDecode(body));
    } on Object {
      return null;
    }
  }

  /// Checks for a newer build.
  ///
  /// A launch check (`force: false`) runs at most once per
  /// [kUpdateCheckInterval], never shows a version the user postponed, and
  /// stamps the attempt only when the server answered. The About row passes
  /// `force: true` to ask again immediately.
  Future<UpdateCheckResult> check({bool force = false}) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (!force) {
      final int last = prefs.getInt(StorageKeys.updateCheckedAt) ?? 0;
      if (now - last < kUpdateCheckInterval.inMilliseconds) {
        return const UpdateCheckResult(UpdateCheckStatus.skipped);
      }
    }

    final UpdateManifest? manifest = await fetchManifest();
    if (manifest == null) {
      return const UpdateCheckResult(UpdateCheckStatus.failed);
    }
    await prefs.setInt(StorageKeys.updateCheckedAt, now);

    final PackageInfo info = await PackageInfo.fromPlatform();
    final int installedCode = int.tryParse(info.buildNumber) ?? 0;
    if (!manifest.isNewerThan(version: info.version, versionCode: installedCode)) {
      return const UpdateCheckResult(UpdateCheckStatus.upToDate);
    }

    final UpdateAsset? asset = manifest.deviceAsset;
    if (asset == null) {
      return const UpdateCheckResult(UpdateCheckStatus.upToDate);
    }

    if (!force &&
        prefs.getString(StorageKeys.updateDismissedVersion) ==
            manifest.version) {
      return const UpdateCheckResult(UpdateCheckStatus.skipped);
    }

    return UpdateCheckResult(
      UpdateCheckStatus.available,
      check: UpdateCheck(manifest: manifest, asset: asset),
    );
  }

  /// Remembers that the user postponed [version], so the launch check stays
  /// silent until the next release.
  Future<void> postpone(String version) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(StorageKeys.updateDismissedVersion, version);
  }

  /// Whether Android already allows this app to install packages.
  Future<bool> canInstallPackages() async {
    try {
      return (await Permission.requestInstallPackages.status).isGranted;
    } on Object {
      return false;
    }
  }

  /// Opens the "install unknown apps" page and answers whether the permission
  /// is granted on return. Always callable again before installing.
  Future<bool> requestInstallPermission() async {
    try {
      final PermissionStatus status = await Permission.requestInstallPackages
          .request();
      if (status.isGranted) return true;
      if (status.isPermanentlyDenied) return await openAppSettings();
      return false;
    } on Object {
      return false;
    }
  }
}
