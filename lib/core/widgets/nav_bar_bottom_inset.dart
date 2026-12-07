import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/navigation/nav_bar_state.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';

/// Reserves the room of the floating navigation bar under a page, and hands
/// that room back to the content while the bar is hidden — so a hidden bar
/// never leaves an empty strip behind it.
class NavBarBottomInset extends StatelessWidget {
  const NavBarBottomInset({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: navBarVisibleNotifier,
      builder: (BuildContext context, bool barVisible, Widget? child) {
        return Padding(
          padding: EdgeInsetsDirectional.only(
            bottom: barVisible
                ? FloatingNavBar.reservedHeight(context)
                : MediaQuery.viewPaddingOf(context).bottom,
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}
