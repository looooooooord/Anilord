import 'package:flutter/foundation.dart';

/// A session that ended while the app was open, waiting to be told.
///
/// The guard sets it; the app shows one non-dismissible dialog over the sign-in
/// screen and clears it. A cold start never sets it, so a deleted account that
/// is discovered at launch lands on the sign-in screen with no popup.
enum AccountNotice { deleted, deviceRevoked }

final ValueNotifier<AccountNotice?> accountNotice =
    ValueNotifier<AccountNotice?>(null);
