import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Returns true when the current session is a real (signed-in) account.
bool isGuestSession(WidgetRef ref) {
  final AppUser? user = ref.read(authControllerProvider).asData?.value;
  return user == null || user.isGuest;
}

/// Shows the floating "please sign in" sheet for guests and returns true when
/// the action was blocked (i.e. the user is a guest).
Future<bool> showGuestAccountPrompt(BuildContext context, WidgetRef ref) async {
  if (!isGuestSession(ref)) return false;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  // The sheet is gone once its button is pressed, so the router is taken
  // before it opens; using the sheet's context after the pop throws.
  final GoRouter router = GoRouter.of(context);
  await AppSheets.show<void>(
    context,
    title: l10n.guestSyncPromptTitle,
    subtitle: l10n.guestSyncPromptBody,
    children: <Widget>[
      const SizedBox(height: AppSpacing.sm),
      FilledButton(
        onPressed: () {
          Navigator.of(context).pop();
          router.go(AppRoutes.signIn);
        },
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        ),
        child: Text(l10n.signInAction),
      ),
      const SizedBox(height: AppSpacing.xs),
      OutlinedButton(
        onPressed: () {
          Navigator.of(context).pop();
          router.go(AppRoutes.register);
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        ),
        child: Text(l10n.registerAction),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'المشاهدة متاحة كضيف.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    ],
  );
  return true;
}
