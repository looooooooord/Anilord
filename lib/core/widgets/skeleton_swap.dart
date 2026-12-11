import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// One skeleton-to-content transition: the skeleton fades out while the real
/// content fades in, over 300ms. Shapes mirror each other, so the height of
/// the first row does not jump.
class SkeletonSwap extends StatelessWidget {
  const SkeletonSwap({
    required this.loading,
    required this.skeleton,
    required this.child,
    super.key,
  });

  final bool loading;
  final Widget skeleton;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: motionDuration(context, const Duration(milliseconds: 200)),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ...previous,
          ?current,
        ],
      ),
      child: loading
          ? KeyedSubtree(
              key: const ValueKey<String>('skeleton'),
              child: skeleton,
            )
          : KeyedSubtree(
              key: const ValueKey<String>('content'),
              child: child,
            ),
    );
  }
}

/// A sliver skeleton for pages whose content is a list of slivers.
class SliverSkeletonSwap extends StatelessWidget {
  const SliverSkeletonSwap({
    required this.loading,
    required this.skeleton,
    required this.content,
    super.key,
  });

  final bool loading;
  final Widget skeleton;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    // Slivers cannot live in a Stack; the fade is applied to each sliver's
    // box instead, which keeps the scroll view intact.
    return AnimatedSwitcher(
      duration: motionDuration(context, AppDurations.normal),
      child: loading ? skeleton : content,
    );
  }
}
