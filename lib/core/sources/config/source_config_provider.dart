import 'dart:async';
import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How long an accepted remote configuration is trusted before a resume
/// triggers a background refresh.
const Duration kSourceConfigTtl = Duration(hours: 6);

/// How long the background fetch may take; the app never waits for it.
const Duration kSourceConfigTimeout = Duration(seconds: 4);

/// Owns the active source configuration.
///
/// The value is available synchronously on the very first build: the last
/// accepted document from local storage, or the bundled one. A remote refresh
/// runs in the background and only replaces the state when it validates, so a
/// broken document can never break the catalogue.
class SourceConfigController extends Notifier<SourceConfig> {
  bool _fetching = false;
  DateTime? _lastAttempt;

  @override
  SourceConfig build() {
    final SourceConfig initial = _cached() ?? SourceConfig.bundled;
    // A post-frame refresh keeps start-up (and the splash) untouched.
    Future<void>.microtask(() => refresh());
    return initial;
  }

  SourceConfig? _cached() {
    final String? raw = ref
        .read(sharedPreferencesProvider)
        .getString(StorageKeys.sourceConfig);
    return SourceConfig.tryParse(raw);
  }

  /// Fetches the remote document once, unless a fetch just happened.
  Future<void> refresh({bool force = false}) async {
    if (_fetching) return;
    final DateTime? attempted = _lastAttempt;
    if (!force &&
        attempted != null &&
        DateTime.now().difference(attempted) < const Duration(minutes: 5)) {
      return;
    }
    _fetching = true;
    _lastAttempt = DateTime.now();
    try {
      final Dio dio = Dio(
        BaseOptions(
          connectTimeout: kSourceConfigTimeout,
          receiveTimeout: kSourceConfigTimeout,
          sendTimeout: kSourceConfigTimeout,
          headers: <String, String>{'User-Agent': kSourceUserAgent},
          responseType: ResponseType.plain,
        ),
      );
      try {
        final Response<String> response = await dio.get<String>(
          kSourceConfigUrl,
        );
        final String? text = response.data;
        if (response.statusCode != 200 || text == null) return;
        final SourceConfig? parsed = SourceConfig.tryParse(text);
        if (parsed == null) return;
        final SourceConfig current = state;
        if (parsed.version < current.version) return;
        final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
        await prefs.setString(StorageKeys.sourceConfig, text);
        await prefs.setInt(
          StorageKeys.sourceConfigFetchedAt,
          DateTime.now().millisecondsSinceEpoch,
        );
        state = parsed;
      } on DioException {
        // Offline or a moved host: the cached configuration keeps working.
      } finally {
        dio.close();
      }
    } finally {
      _fetching = false;
    }
  }

  /// Called when the app returns to the foreground.
  void refreshIfStale() {
    final int? stamp = ref
        .read(sharedPreferencesProvider)
        .getInt(StorageKeys.sourceConfigFetchedAt);
    if (stamp == null) {
      unawaited(refresh());
      return;
    }
    final DateTime fetched = DateTime.fromMillisecondsSinceEpoch(stamp);
    if (DateTime.now().difference(fetched) >= kSourceConfigTtl) {
      unawaited(refresh());
    }
  }

  /// Used by the diagnostics screen and by tests; never shown to the user.
  @visibleForTesting
  String describe() => jsonEncode(<String, Object?>{
    'version': state.version,
    'sources': state.sources.length,
  });
}

final sourceConfigProvider =
    NotifierProvider<SourceConfigController, SourceConfig>(
      SourceConfigController.new,
    );
