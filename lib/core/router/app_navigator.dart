import 'package:material_ui/material_ui.dart';

/// The app's single root navigator.
///
/// The update gate lives above the navigator, inside the app builder, so it
/// pushes its card with this key instead of an inherited context.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
