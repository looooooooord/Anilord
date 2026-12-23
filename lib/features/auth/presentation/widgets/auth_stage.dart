import 'dart:ui' show ImageFilter;

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The persistent stage behind every auth and first-run step.
///
/// The background, the soft brand glow and the system-bar styling live here
/// and are built once. Route changes inside the auth flow only animate the
/// content area, so the stage never rebuilds or flashes between steps.
class AuthStage extends StatelessWidget {
  const AuthStage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[const _AuthGlow(), child],
      ),
    );
  }
}

/// A single, very soft brand glow in the top corner: depth without a gradient
/// background. It is part of the persistent stage and never animates.
class _AuthGlow extends StatelessWidget {
  const _AuthGlow();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    return PositionedDirectional(
      top: -AppSpacing.xxl * 7,
      start: -AppSpacing.xxl * 6,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 90, sigmaY: 90),
            child: Container(
              width: AppSpacing.xxl * 15,
              height: AppSpacing.xxl * 15,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    scheme.primary.withValues(alpha: isDark ? 0.16 : 0.1),
                    scheme.primary.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
