import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Terminates the Firestore instance and clears its local persistence.
Future<void> wipeFirestoreCacheNow() async {
  await FirebaseFirestore.instance.terminate();
  await FirebaseFirestore.instance.clearPersistence();
}

/// Runs a cache wipe that could not finish during the sign-out.
///
/// `clearPersistence()` refuses while a listener is alive, so a wipe that runs
/// mid-sign-out can fail. The flag it leaves behind is retried here before the
/// first Firestore use of the next cold start, so the previous account's
/// cached documents are never readable by the next one.
Future<void> clearPendingFirestoreWipe() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(StorageKeys.firestorePendingWipe) != true) return;
  await ensurePendingFirestoreWipeDone(
    preferences: preferences,
    wipe: wipeFirestoreCacheNow,
  );
}

/// Completes a pending wipe with a bounded timeout before any Firestore read.
///
/// On timeout the flag stays set so the next launch retries; the caller can
/// continue instead of holding the first frame forever.
Future<void> ensurePendingFirestoreWipeDone({
  required SharedPreferences preferences,
  required Future<void> Function() wipe,
  Duration timeout = const Duration(seconds: 3),
}) async {
  if (preferences.getBool(StorageKeys.firestorePendingWipe) != true) return;
  try {
    await wipe().timeout(timeout);
    await preferences.remove(StorageKeys.firestorePendingWipe);
  } on Object catch (error) {
    DiagnosticsLog.instance.error('firestore', error);
  }
}

/// The wipe step used at startup. Tests override it to control ordering.
typedef FirestoreWipe = Future<void> Function();

final firestorePendingWipeProvider = Provider<FirestoreWipe>(
  (Ref ref) => wipeFirestoreCacheNow,
);
