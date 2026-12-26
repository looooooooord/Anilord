import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The content frame shared by every auth screen: safe insets and a scrollable,
/// centered column that stays clear of the keyboard. The persistent background,
/// glow and stage belong to [EntryShell], which sits above the auth flow, so
/// this frame is transparent and only the content area moves between steps.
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
      backgroundColor: AppColors.transparent,
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double minHeight =
                      (constraints.maxHeight - AppSpacing.xxl * 2).clamp(
                        0.0,
                        double.infinity,
                      );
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
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                    icon: const Icon(AppIcons.caretLeft),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
