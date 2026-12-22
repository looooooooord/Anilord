import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Reports how many bytes arrived out of the total; the total is -1 when the
/// server does not send a length.
typedef UpdateProgress = void Function(int received, int total);

/// Fetches the published APK and hands it to the system installer.
abstract final class AppUpdateDownload {
  static const MethodChannel _channel = MethodChannel(
    'com.anilord.app/settings',
  );

  /// Downloads [url] into the app cache and returns the file.
  ///
  /// Progress is reported as it arrives, so the sheet can draw a real bar.
  static Future<File> fetch({
    required String url,
    required UpdateProgress onProgress,
    CancelToken? cancel,
    String fileName = 'anilord-update.apk',
  }) async {
    final Directory cache = await getTemporaryDirectory();
    final Directory folder = Directory('${cache.path}/updates');
    if (!await folder.exists()) await folder.create(recursive: true);
    final File target = File('${folder.path}/$fileName');
    if (await target.exists()) await target.delete();

    final Dio dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(minutes: 10),
        followRedirects: true,
        headers: const <String, String>{'Accept': 'application/octet-stream'},
      ),
    );
    await dio.download(
      url,
      target.path,
      cancelToken: cancel,
      deleteOnError: true,
      onReceiveProgress: (int received, int total) {
        onProgress(received, total > 0 ? total : -1);
      },
    );
    return target;
  }

  /// Opens the system installer for [file]. False means the user has to
  /// finish the job from the release page.
  static Future<bool> install(File file) async {
    try {
      return await _channel.invokeMethod<bool>('installApk', <String, Object?>{
            'path': file.path,
          }) ??
          false;
    } on Object {
      return false;
    }
  }
}
