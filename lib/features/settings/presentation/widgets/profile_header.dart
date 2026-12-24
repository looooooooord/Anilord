import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_avatar.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ProfileHeader extends ConsumerWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppUser? user = ref.watch(authControllerProvider).asData?.value;
    if (user == null) return const SizedBox.shrink();

    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isGuest = user.isGuest;
    final String displayName = isGuest ? l10n.guestName : user.displayName;
    final String? username = isGuest ? null : user.username;

    return Column(
      children: <Widget>[
        Semantics(
          label: l10n.profilePhoto,
          button: !isGuest,
          // No Hero here: the Profile page draws the same picture larger, and
          // a flight between two sizes moved the circle while the route
          // animated. The shared image cache keeps the picture identical on
          // both pages, and the fixed box keeps the layout still.
          child: InkWell(
            onTap: isGuest ? null : () => context.push(AppRoutes.profile),
            customBorder: const CircleBorder(),
            child: AppAvatar(
              avatarUrl: user.avatarUrl,
              displayName: displayName,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (username != null) ...<Widget>[
          Text(
            '@$username',
            textDirection: TextDirection.ltr,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Text(
          displayName,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (isGuest)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: AppSpacing.md),
            child: FilledButton(
              onPressed: () => context.push(AppRoutes.signIn),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
                textStyle: theme.textTheme.labelLarge,
              ),
              child: Text(l10n.signInAction),
            ),
          ),
      ],
    );
  }
}
