import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

import 'package:anilord/core/theme/app_motion.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// The one press feedback of the app: a 0.98 scale over 120ms, and a 2px
/// neutral ring while the control holds keyboard focus.
///
/// Cards pass their ink highlight down through [pressed] so a drag that
/// cancels the tap never leaves them scaled. Controls without their own ink
/// can leave it null and the widget listens for the pointer itself.
class PressableScale extends StatefulWidget {
  const PressableScale({
    required this.child,
    this.pressed,
    this.borderRadius = AppRadii.largeShape,
    this.scale = 0.98,
    this.enabled = true,
    super.key,
  });

  final Widget child;
  final bool? pressed;
  final BorderRadius borderRadius;
  final double scale;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pointerDown = false;
  bool _focused = false;

  bool get _pressed => widget.pressed ?? _pointerDown;

  void _setPointer(bool down) {
    if (widget.pressed != null) return;
    if (_pointerDown == down) return;
    setState(() => _pointerDown = down);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color ring = scheme.onSurface.withValues(alpha: 0.5);

    return FocusableActionDetector(
      enabled: widget.enabled,
      onShowFocusHighlight: (bool value) {
        if (_focused == value) return;
        setState(() => _focused = value);
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _setPointer(true),
        onPointerUp: (_) => _setPointer(false),
        onPointerCancel: (_) => _setPointer(false),
        child: MotionBuilder<double>(
          value: widget.enabled && _pressed ? widget.scale : 1,
          motion: AppMotionTokens.pressMotion(context),
          converter: const SingleMotionConverter(),
          builder: (BuildContext context, double scale, Widget? child) =>
              Transform.scale(scale: scale, child: child),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: AppCurves.standard,
            foregroundDecoration: _focused
                ? BoxDecoration(
                    borderRadius: widget.borderRadius,
                    border: Border.all(color: ring, width: 2),
                  )
                : null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
