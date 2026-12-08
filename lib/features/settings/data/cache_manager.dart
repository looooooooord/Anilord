import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/images/image_cache_manager.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';

/// Measures and clears the in-memory picture cache. Downloads join this
/// figure in the next stage.
abstract final class CacheManager {
  static const int _cacheBudgetBytes = 512 * 1024 * 1024;

  static int get imageBytes =>
      PaintingBinding.instance.imageCache.currentSizeBytes;

  /// The share of the cache budget in use, for the slim usage bar.
  static double get usageFraction =>
      (imageBytes / _cacheBudgetBytes).clamp(0.0, 1.0);

  /// Clears every decoded picture and returns how many bytes were freed.
  ///
  /// The disk cache is emptied behind the scenes: it lives in a separate
  /// isolate-backed store and waiting on it would block the confirmation.
  static int clearImages() {
    final ImageCache cache = PaintingBinding.instance.imageCache;
    final int before = cache.currentSizeBytes;
    cache.clear();
    cache.clearLiveImages();
    unawaited(AppImageCacheManager.clear());
    final int freed = before - cache.currentSizeBytes;
    return freed < 0 ? 0 : freed;
  }
}

/// A compact, localised file size.
String formatBytes(BuildContext context, int bytes) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  final AppNumbers numbers = appNumbersOf(context);
  if (bytes >= 1024 * 1024) {
    final double value = bytes / (1024 * 1024);
    return l10n.sizeMb(
      numbers.decimal(value, fractionDigits: value >= 10 ? 0 : 1),
    );
  }
  final double value = bytes / 1024;
  return l10n.sizeKb(
    numbers.decimal(value, fractionDigits: value >= 10 ? 0 : 1),
  );
}
