import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// One scroll controller per tab branch. The shell container attaches each
/// controller through [PrimaryScrollController], and the dock reads the active
/// one to scroll back to the top.
final tabScrollControllersProvider = Provider<List<ScrollController>>((
  Ref ref,
) {
  final List<ScrollController> controllers = List<ScrollController>.generate(
    4,
    (_) => ScrollController(),
  );
  ref.onDispose(() {
    for (final ScrollController controller in controllers) {
      controller.dispose();
    }
  });
  return controllers;
});
