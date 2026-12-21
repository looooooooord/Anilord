import 'package:material_ui/material_ui.dart';
import 'package:anilord/core/theme/app_colors.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The main action: a full-width pill in brand red, with a small inline
/// spinner while it waits.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    required this.label,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.primary.withValues(alpha: 0.55),
        disabledForegroundColor: scheme.onPrimary.withValues(alpha: 0.9),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        textStyle: theme.textTheme.labelLarge,
      ),
      child: AnimatedSwitcher(
        duration: AppDurations.fast,
        child: loading
            ? SizedBox(
                key: const ValueKey<String>('spinner'),
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onPrimary,
                ),
              )
            : Text(label, key: ValueKey<String>(label)),
      ),
    );
  }
}

/// The secondary action: a white pill with Google's own four-colour mark.
class AuthGoogleButton extends StatelessWidget {
  const AuthGoogleButton({
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    const Color ink = AppColors.googleInk;

    return OutlinedButton(
      onPressed: enabled && !loading ? onPressed : null,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: AppColors.mediaWhite,
        foregroundColor: ink,
        disabledBackgroundColor: AppColors.mediaWhite.withValues(alpha: 0.55),
        disabledForegroundColor: ink.withValues(alpha: 0.6),
        side: BorderSide(
          color: scheme.brightness == Brightness.dark
              ? AppColors.transparent
              : AppColors.googleBorder,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        textStyle: theme.textTheme.labelLarge?.copyWith(color: ink),
      ),
      child: AnimatedSwitcher(
        duration: AppDurations.fast,
        child: loading
            ? SizedBox(
                key: const ValueKey<String>('spinner'),
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onSurfaceVariant,
                ),
              )
            : Row(
                key: ValueKey<String>(label),
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(painter: _GoogleMarkPainter()),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(child: Text(label)),
                ],
              ),
      ),
    );
  }
}

/// Google's four-colour G, drawn so the mark stays crisp at every size.
class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  static const Color _blue = AppColors.googleBlue;
  static const Color _green = AppColors.googleGreen;
  static const Color _yellow = AppColors.googleYellow;
  static const Color _red = AppColors.googleRed;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.width;
    final Offset center = Offset(unit / 2, unit / 2);
    final double radius = unit * 0.42;
    final double stroke = unit * 0.2;
    final Rect oval = Rect.fromCircle(center: center, radius: radius);

    void arc(Color color, double start, double sweep) {
      canvas.drawArc(
        oval,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }

    const double pi = 3.1415926535897932;
    // Four equal arcs, one per colour, centred on the four sides.
    arc(_blue, -3 * pi / 4, pi / 2);
    arc(_green, -pi / 4, pi / 2);
    arc(_yellow, pi / 4, pi / 2);
    arc(_red, 3 * pi / 4, pi / 2);

    // The blue bar that reaches from the middle to the right edge.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          center.dx,
          center.dy - stroke / 2,
          radius + stroke / 2,
          stroke,
        ),
        Radius.circular(stroke / 2),
      ),
      Paint()..color = _blue,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A thin divider with one short word in the middle.
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

/// The quiet prompt at the bottom of the auth screens.
class AuthFooterPrompt extends StatelessWidget {
  const AuthFooterPrompt({
    required this.prompt,
    required this.action,
    required this.onPressed,
    super.key,
  });

  final String prompt;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        textStyle: theme.textTheme.labelMedium,
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: prompt,
              style: DefaultTextStyle.of(context).style
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
            TextSpan(
              text: action,
              style: DefaultTextStyle.of(context).style
                  .copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
