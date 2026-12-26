import 'package:flutter/foundation.dart';

/// Debug-only stopwatch around one catalogue call.
///
/// Release builds return the call untouched: there is no output, no listener
/// and no allocation beyond the future itself. Debug builds print one line per
/// call so a slow endpoint is visible in the console.
Future<T> timedSource<T>(
  String sourceId,
  String operation,
  Future<T> Function() run,
) {
  if (!kDebugMode) return run();
  final Stopwatch watch = Stopwatch()..start();
  return run().whenComplete(() {
    watch.stop();
    debugPrint('[timing] $sourceId/$operation ${watch.elapsedMilliseconds}ms');
  });
}
