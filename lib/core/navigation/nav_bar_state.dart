import 'package:flutter/foundation.dart';

/// The floating navigation bar's visibility, shared with everything that has
/// to sit above it (toasts, the back-to-top button).
final ValueNotifier<bool> navBarVisibleNotifier = ValueNotifier<bool>(true);
