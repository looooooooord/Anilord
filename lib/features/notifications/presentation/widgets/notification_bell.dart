import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/notifications/data/notification_center_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// The bell above the profile, with the unread count on it.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int unread = ref.watch(unreadNotificationsProvider);

    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Center(
            child: IconButton(
              onPressed: () => context.push(AppRoutes.notifications),
              tooltip: l10n.notificationsTitle,
              icon: Icon(
                PhosphorIconsRegular.bell,
                size: 22,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (unread > 0)
            PositionedDirectional(
              end: 2,
              top: 4,
              child: TweenAnimationBuilder<double>(
                key: ValueKey<int>(unread),
                tween: Tween<double>(begin: 0.6, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder: (BuildContext context, double scale, Widget? child) =>
                    Transform.scale(scale: scale, child: child),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: AppRadii.pillShape,
                    border: Border.all(color: scheme.surface, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimary,
                      fontSize: 9,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
