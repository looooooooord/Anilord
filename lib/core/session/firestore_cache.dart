import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';

/// Runs a cache wipe that could not finish during the sign-out.
///
/// `clearPersistence()` refuses while a listener is alive, so a wipe that runs
/// mid-sign-out can fail. The flag it leaves behind is retried here, before the
/// first Firestore use of the next cold start, so the previous account's
/// cached documents are never readable by the next one.
Future<void> clearPendingFirestoreWipe() async {
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(StorageKeys.firestorePendingWipe) != true) return;
  try {
    // Never terminate: a terminated FirebaseFirestore instance cannot be used
    // again in this process, which silently stopped every later read and write.
    // clearPersistence() is safe before the first Firestore use.
    await FirebaseFirestore.instance.clearPersistence();
    await preferences.remove(StorageKeys.firestorePendingWipe);
  } on Object catch (error) {
    DiagnosticsLog.instance.error('firestore', error);
  }
}
