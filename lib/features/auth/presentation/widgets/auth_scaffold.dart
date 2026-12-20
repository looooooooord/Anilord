import 'dart:ui' show ImageFilter;

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// The frame shared by every auth screen: the active background, one very soft
/// brand glow in the top corner, safe insets and a scrollable, centered column
/// that stays clear of the keyboard.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.children,
    this.showBack = false,
    this.onBack,
    super.key,
  });

  final List<Widget> children;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Stack(
          children: [
            const _AuthGlow(),
            SafeArea(
              child: Stack(
                children: [
                  LayoutBuilder(
                    builder:
                        (BuildContext context, BoxConstraints constraints) {
                          final double minHeight =
                              (constraints.maxHeight - AppSpacing.xxl * 2)
                                  .clamp(0.0, double.infinity);
                          return SingleChildScrollView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xl,
                              vertical: AppSpacing.xxl,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(minHeight: minHeight),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 420,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: children,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                  ),
                  if (showBack)
                    PositionedDirectional(
                      top: AppSpacing.xs,
                      start: AppSpacing.sm,
                      child: IconButton(
                        onPressed: onBack,
                        tooltip: l10n.authBack,
                        icon: const Icon(PhosphorIconsRegular.caretLeft),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single, very soft brand glow in the top corner: depth without a gradient
/// background.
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
    );
  }
}
