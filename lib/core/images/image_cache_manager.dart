import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The one disk cache every network image uses.
///
/// The library default keeps pictures forever, so a device that browsed many
/// titles slowly filled its storage with posters it would never show again.
/// This cache is bounded by count and by age, and is the single source the
/// «مسح ذاكرة التخزين المؤقت» action clears alongside the decoded images.
abstract final class AppImageCacheManager {
  static const String key = 'anilord-images';

  static final CacheManager instance = CacheManager(
    Config(
      key,
      stalePeriod: const Duration(days: 7),
      // A few hundred covers is more than a long scroll can ask for; older
      // files are evicted least-recently-used once the limit is reached.
      maxNrOfCacheObjects: 300,
      repo: JsonCacheInfoRepository(databaseName: key),
      fileService: HttpFileService(),
    ),
  );

  /// Removes every stored picture and its index, off the UI thread.
  static Future<void> clear() async {
    try {
      await instance.emptyCache();
    } on Object {
      // A cache that cannot be cleared only costs space until the next sweep.
    }
  }
}
