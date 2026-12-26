import 'package:flutter/foundation.dart';

/// Minimal debug-only console log. Release builds do nothing: no files, no
/// storage, no UI.
void logEvent(String scope, String message) {
  if (kDebugMode) debugPrint('[$scope] $message');
}

void logError(String scope, Object error, [StackTrace? stack]) {
  if (!kDebugMode) return;
  final String suffix = stack == null ? '' : '\n$stack';
  debugPrint('[$scope] error ${error.runtimeType}$suffix');
}
