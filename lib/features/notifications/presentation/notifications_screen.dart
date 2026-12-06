import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/skeleton_swap.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/notifications/data/notification_center_providers.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';

/// The in-app notifications centre: new episodes and finished downloads, in
/// one list grouped by day and kept for thirty days.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Picks up whatever the background check recorded while the app was away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationStore.instance?.mergeInbox();
    });
  }

  Future<void> _open(AppNotification item) async {
    await NotificationStore.instance?.markRead(item.id);
    if (!mounted || item.route.isEmpty) return;
    context.push(item.route);
  }

  Future<void> _remove(AppNotification item) async {
    final NotificationStore? store = NotificationStore.instance;
    if (store == null) return;
    await store.remove(item.id);
    if (!mounted) return;
    AppToast.show(
      context,
      AppLocalizations.of(context).notificationDeleted,
      actionLabel: AppLocalizations.of(context).undo,
      onAction: () => store.add(item),
    );
  }

  Future<void> _clearAll() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.notificationsClearAllTitle,
      message: l10n.notificationsClearAllBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.clearAll,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true) return;
    await NotificationStore.instance?.clear();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final AsyncValue<List<AppNotification>> items = ref.watch(
      notificationsProvider,
    );
    final int unread = ref.watch(unreadNotificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notificationsTitle),
        actions: <Widget>[
          if (unread > 0)
            IconButton(
              tooltip: l10n.notificationsMarkAllRead,
              onPressed: () => NotificationStore.instance?.markAllRead(),
              icon: const Icon(PhosphorIconsRegular.checks),
            ),
          PopupMenuButton<void>(
            tooltip: l10n.clearAll,
            color: theme.colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 3,
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.largeShape,
            ),
            icon: const Icon(PhosphorIconsRegular.dotsThreeVertical),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<void>>[
              PopupMenuItem<void>(
                onTap: _clearAll,
                child: Text(
                  l10n.clearAll,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      body: SkeletonSwap(
        loading: items.isLoading,
        skeleton: const _Skeleton(),
        child: items.when(
        loading: () => const SizedBox.shrink(),
        error: (Object error, StackTrace stack) => const _Skeleton(),
        data: (List<AppNotification> list) {
          if (list.isEmpty) return _Empty(l10n: l10n);
          final List<Widget> children = <Widget>[];
          _group(
            children,
            list,
            l10n.notificationsToday,
            (AppNotification item) =>
                _isSameDay(item.createdAt, DateTime.now()),
          );
          _group(
            children,
            list,
            l10n.notificationsYesterday,
            (AppNotification item) => _isSameDay(
              item.createdAt,
              DateTime.now().subtract(const Duration(days: 1)),
            ),
          );
          _group(
            children,
            list,
            l10n.notificationsOlder,
            (AppNotification item) =>
                item.createdAt.isBefore(
                  DateTime.now().subtract(const Duration(days: 1)),
                ) &&
                !_isSameDay(item.createdAt, DateTime.now()),
          );
          return ListView(
            padding: const EdgeInsetsDirectional.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.xl,
            ),
            children: children,
          );
        },
      ),
      ),
    );
  }

  void _group(
    List<Widget> children,
    List<AppNotification> list,
    String title,
    bool Function(AppNotification item) test,
  ) {
    final List<AppNotification> group = <AppNotification>[
      for (final AppNotification item in list)
        if (test(item)) item,
    ];
    if (group.isEmpty) return;
    children.add(
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Text(
          title,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    for (final AppNotification item in group) {
      children.add(
        _NotificationRow(
          item: item,
          onTap: () => _open(item),
          onDismissed: () => _remove(item),
        ),
      );
    }
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _NotificationRow extends ConsumerWidget {
  const _NotificationRow({
    required this.item,
    required this.onTap,
    required this.onDismissed,
  });

  final AppNotification item;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final DensityTokens density = DensityTokens.of(
      ref.watch(appSettingsProvider).density,
    );
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool rtl = Directionality.of(context) == TextDirection.rtl;

    return Dismissible(
      key: ValueKey<String>(item.id),
      direction: DismissDirection.horizontal,
      onDismissed: (DismissDirection _) => onDismissed(),
      background: _background(scheme, rtl),
      secondaryBackground: _background(scheme, !rtl),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: density.notificationRowPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _cover(context, scheme),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    AppTitleText(
                      item.title,
                      maxLines: 1,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: item.read
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: item.read
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _relative(context, l10n, item.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (!item.read)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, ColorScheme scheme) {
    return SizedBox(
      width: 44,
      height: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          AppNetworkImage(
            url: item.coverUrl,
            width: 44,
            height: 64,
            radius: 8,
            cacheWidth: (44 * MediaQuery.devicePixelRatioOf(context)).round(),
            cacheHeight: (64 * MediaQuery.devicePixelRatioOf(context)).round(),
          ),
          if (item.isDownload)
            PositionedDirectional(
              end: -4,
              bottom: -4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.kind == AppNotificationKind.downloadFailed
                      ? PhosphorIconsFill.warningCircle
                      : PhosphorIconsFill.downloadSimple,
                  size: 12,
                  color: item.kind == AppNotificationKind.downloadFailed
                      ? scheme.error
                      : scheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _background(ColorScheme scheme, bool alignEnd) {
    return Container(
      color: scheme.surfaceContainerHighest,
      alignment: alignEnd
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Icon(
        PhosphorIconsRegular.trash,
        size: 18,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  static String _relative(
    BuildContext context,
    AppLocalizations l10n,
    DateTime time,
  ) {
    final AppNumbers numbers = appNumbersOf(context);
    final Duration delta = DateTime.now().difference(time);
    if (delta.inMinutes < 1) return l10n.timeNow;
    if (delta.inMinutes < 60) {
      return numbers.text(l10n.timeMinutesAgo(delta.inMinutes));
    }
    if (delta.inHours < 24) {
      return numbers.text(l10n.timeHoursAgo(delta.inHours));
    }
    return numbers.text(l10n.timeDaysAgo(delta.inDays));
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.bellSlash,
            size: 40,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.notificationsEmpty,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color tone = scheme.surfaceContainerHighest.withValues(alpha: 0.6);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: <Widget>[
        for (int i = 0; i < 6; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 64,
                  decoration: BoxDecoration(
                    color: tone,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(height: 10, width: 160, color: tone),
                      const SizedBox(height: 8),
                      Container(height: 10, width: 220, color: tone),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
