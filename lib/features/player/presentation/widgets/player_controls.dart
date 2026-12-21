import 'package:anilord/core/theme/app_icons.dart';
import 'package:material_ui/material_ui.dart';

/// What the big center control shows right now.
enum PlayerCenterState { play, pause, loading, failure }

/// The large center control: play, pause, loading spinner or failure mark.
class PlayerCenterControl extends StatelessWidget {
  const PlayerCenterControl({
    required this.state,
    required this.onTap,
    this.tooltip,
    this.size = 64,
    super.key,
  });

  final PlayerCenterState state;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (state) {
      PlayerCenterState.loading => const SizedBox(
        width: 30,
        height: 30,
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: Colors.white,
        ),
      ),
      PlayerCenterState.failure => const Icon(
        AppIcons.warningCircle,
        size: 34,
        color: Colors.white,
      ),
      PlayerCenterState.play => const Icon(
        AppIcons.playFill,
        size: 34,
        color: Colors.white,
      ),
      PlayerCenterState.pause => const Icon(
        AppIcons.pauseFill,
        size: 34,
        color: Colors.white,
      ),
    };
    final Widget button = SizedBox(
      width: size,
      height: size,
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: state == PlayerCenterState.loading ? null : onTap,
          customBorder: const CircleBorder(),
          child: Center(
            child: state == PlayerCenterState.loading
                ? child
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder:
                        (Widget child, Animation<double> animation) =>
                            ScaleTransition(scale: animation, child: child),
                    child: KeyedSubtree(
                      key: ValueKey<PlayerCenterState>(state),
                      child: child,
                    ),
                  ),
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
