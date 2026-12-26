import 'dart:async';

/// Runs startup steps in a bounded, guarded sequence.
///
/// A failing step falls back to [fallback] (or null); it never stops the next
/// step and never prevents the first frame. This guard keeps a bad cache, a
/// missing plugin or an unavailable backend from exiting the app on launch.
class StartupGuard {
  Future<T?> step<T>(
    String name,
    Future<T> Function() run, {
    T? fallback,
    Duration? timeout,
  }) async {
    try {
      Future<T> future = run();
      if (timeout != null) {
        future = future.timeout(timeout);
      }
      return await future;
    } on Object {
      return fallback;
    }
  }

  void stepSync(String name, void Function() run) {
    try {
      run();
    } on Object {
      // A broken synchronous step must not stop startup.
    }
  }
}
