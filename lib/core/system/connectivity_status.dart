import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The device's current connectivity, as one reactive flag.
///
/// The first value is unknown until the platform reports it; an unknown state
/// counts as online, so the forms stay usable until the platform says
/// otherwise.
final connectivityStatusProvider = StreamProvider<List<ConnectivityResult>>((
  Ref ref,
) {
  return Connectivity().onConnectivityChanged;
});

/// Whether the device is certainly offline right now.
final offlineProvider = Provider<bool>((Ref ref) {
  final List<ConnectivityResult>? results = ref
      .watch(connectivityStatusProvider)
      .value;
  if (results == null || results.isEmpty) return false;
  return !results.any(
    (ConnectivityResult result) => result != ConnectivityResult.none,
  );
});
