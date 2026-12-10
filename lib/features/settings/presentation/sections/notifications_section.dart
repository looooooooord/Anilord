import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:anilord/features/notifications/data/notification_settings_shortcut.dart';
import 'package:anilord/features/notifications/data/notification_status.dart';
import 'package:anilord/features/notifications/data/notification_store.dart';
import 'package:anilord/features/notifications/domain/notification_preferences.dart';
import 'package:anilord/features/settings/presentation/widgets/diagnostics_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

class NotificationsSection extends ConsumerStatefulWidget {
  const NotificationsSection({super.key});

  @override
  ConsumerState<NotificationsSection> createState() =>
      _NotificationsSectionState();
}

class _NotificationsSectionState extends ConsumerState<NotificationsSection> {
  bool _checking = false;
  bool _testing = false;

  /// The log stays hidden until the last-check row is long-pressed.
  bool _logUnlocked = false;
  int _hiddenTaps = 0;

  Future<void> _toggle(
    BuildContext context,
    Future<bool> Function() action,
  ) async {
    final bool applied = await action();
    if (applied || !context.mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    AppToast.show(
      context,
      l10n.notificationsDenied,
      actionLabel: l10n.openSettingsAction,
      onAction: () => unawaited(openNotificationSettings()),
    );
  }

  String _time(BuildContext context, int minutes) {
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
  }

  String _lastCheck(BuildContext context, DateTime? at) {
    if (at == null) return AppLocalizations.of(context).notificationNever;
    final MaterialLocalizations material = MaterialLocalizations.of(context);
    return '${material.formatShortDate(at)} '
        '${material.formatTimeOfDay(
          TimeOfDay.fromDateTime(at),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        )}';
  }

  Future<void> _pickTime(
    BuildContext context,
    NotificationSettingsController controller,
    NotificationPreferences preferences, {
    required bool from,
  }) async {
    final int current = from
        ? preferences.quietFromMinutes
        : preferences.quietToMinutes;
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    final int minutes = picked.hour * 60 + picked.minute;
    if (from) {
      await controller.setQuietFrom(minutes);
    } else {
      await controller.setQuietTo(minutes);
    }
  }

  Future<void> _sendTest(BuildContext context) async {
    if (_testing) return;
    setState(() => _testing = true);
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      final bool granted = await NotificationService.instance
          .requestPermission();
      if (!granted) {
        if (context.mounted) AppToast.show(context, l10n.notificationsDenied);
        return;
      }
      await NotificationService.instance.showTest(
        title: l10n.notificationTestTitle,
        body: l10n.notificationTestBody,
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _checkNow(BuildContext context) async {
    if (_checking) return;
    setState(() => _checking = true);
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      final int posted = await runNotificationCheckNow(
        ref.read(sharedPreferencesProvider),
      );
      await NotificationStore.instance?.mergeInbox();
      if (!context.mounted) return;
      AppToast.show(context, l10n.notificationCheckDone(posted));
    } finally {
      if (mounted) {
        setState(() => _checking = false);
        ref.invalidate(notificationStatusProvider);
      }
    }
  }

  Future<void> _allowBattery(BuildContext context) async {
    await requestBatteryExemption();
    if (!mounted) return;
    ref.invalidate(notificationStatusProvider);
  }

  void _hiddenTap() {
    _hiddenTaps++;
    if (_hiddenTaps < 3 || _logUnlocked) return;
    setState(() => _logUnlocked = true);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final NotificationPreferences prefs = ref.watch(
      notificationSettingsProvider,
    );
    final NotificationSettingsController controller = ref.read(
      notificationSettingsProvider.notifier,
    );
    final AsyncValue<NotificationStatus> status = ref.watch(
      notificationStatusProvider,
    );
    final NotificationStatus? current = status.asData?.value;

    return SettingsSection(
      title: l10n.settingsSectionNotifications,
      children: <Widget>[
        SettingsSwitchRow(
          icon: PhosphorIconsRegular.bell,
          title: l10n.settingsNewEpisodes,
          value: prefs.newEpisodes,
          onChanged: (bool value) =>
              _toggle(context, () => controller.setNewEpisodes(value)),
        ),
        SettingsSwitchRow(
          icon: PhosphorIconsRegular.bellRinging,
          title: l10n.settingsLibraryAlerts,
          value: prefs.libraryAlerts,
          onChanged: (bool value) =>
              _toggle(context, () => controller.setLibraryAlerts(value)),
        ),
        SettingsSwitchRow(
          icon: PhosphorIconsRegular.moon,
          title: l10n.settingsQuietHours,
          value: prefs.quietHours,
          onChanged: (bool value) =>
              _toggle(context, () => controller.setQuietHours(value)),
        ),
        if (prefs.quietHours) ...<Widget>[
          SettingsRow(
            icon: PhosphorIconsRegular.clock,
            title: l10n.settingsQuietFrom,
            value: _time(context, prefs.quietFromMinutes),
            onTap: () =>
                _pickTime(context, controller, prefs, from: true),
          ),
          SettingsRow(
            icon: PhosphorIconsRegular.clock,
            title: l10n.settingsQuietTo,
            value: _time(context, prefs.quietToMinutes),
            onTap: () =>
                _pickTime(context, controller, prefs, from: false),
          ),
        ],
        // Compact system status: what the phone actually allows.
        SettingsRow(
          icon: PhosphorIconsRegular.bell,
          title: l10n.notificationPermissionRow,
          value: current == null
              ? '—'
              : (current.permissionGranted
                    ? l10n.notificationPermissionOn
                    : l10n.notificationPermissionOff),
          onTap: () => unawaited(openNotificationSettings()),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.moon,
          title: l10n.notificationBatteryRow,
          value: current == null
              ? '—'
              : (current.batteryRestricted
                    ? l10n.notificationBatteryOff
                    : l10n.notificationBatteryOn),
          onTap: () => unawaited(_allowBattery(context)),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: _hiddenTap,
          child: SettingsRow(
            icon: PhosphorIconsRegular.clock,
            title: l10n.notificationLastCheckRow,
            value: _lastCheck(context, current?.lastCheck),
          ),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.bellRinging,
          title: l10n.notificationSendTest,
          value: _testing ? l10n.notificationChecking : null,
          onTap: () => unawaited(_sendTest(context)),
        ),
        SettingsRow(
          icon: PhosphorIconsRegular.checks,
          title: l10n.notificationCheckNow,
          value: _checking ? l10n.notificationChecking : null,
          onTap: () => unawaited(_checkNow(context)),
        ),
        if (_logUnlocked)
          SettingsRow(
            icon: PhosphorIconsRegular.export,
            title: l10n.notificationDiagnosticsTitle,
            subtitle: l10n.notificationDiagnosticsHint,
            onTap: () => unawaited(showDiagnosticsSheet(context)),
          ),
      ],
    );
  }
}
