import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/notifications/data/notification_ids.dart';
import 'package:anilord/features/notifications/data/notification_run_store.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/data/notification_worker.dart';
import 'package:anilord/features/notifications/domain/notification_report.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hidden diagnostics for the episode notifications: permission, channels,
/// the periodic task and the last check, with three buttons to test on a real
/// phone. It never shows a source name, a title, a URL or account data.
class NotificationsDiagnosticsScreen extends StatefulWidget {
  const NotificationsDiagnosticsScreen({super.key});

  @override
  State<NotificationsDiagnosticsScreen> createState() =>
      _NotificationsDiagnosticsScreenState();
}

class _NotificationsDiagnosticsScreenState
    extends State<NotificationsDiagnosticsScreen> {
  static const List<String> _expectedChannels = <String>[
    NotificationService.episodesChannelId,
    NotificationService.libraryChannelId,
    NotificationService.downloadsChannelId,
    NotificationService.updatesChannelId,
  ];

  bool _loading = true;
  bool _busy = false;
  bool _permission = false;
  List<NotificationChannelStatus> _channels =
      const <NotificationChannelStatus>[];
  NotificationDiagnosticsState _state = const NotificationDiagnosticsState();
  NotificationScheduleState _schedule = const NotificationScheduleState();
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (!NotificationService.instance.isReady) {
      try {
        await NotificationService.instance.initialize(
          episodesChannelName: l10n.notificationNewEpisodesChannel,
          libraryChannelName: l10n.notificationLibraryChannel,
          downloadsChannelName: l10n.downloadNotificationChannel,
          updatesChannelName: l10n.updateNotificationChannel,
        );
      } on Object catch (error) {
        DiagnosticsLog.instance.error('notify', error);
      }
    }
    final bool enabled = await NotificationService.instance.areEnabled();
    final List<NotificationChannelStatus> channels =
        await NotificationService.instance.channelStatuses();
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final NotificationDiagnosticsState state =
        await NotificationDiagnosticsStore(preferences).loadFresh(
          reload: true,
        );
    final NotificationScheduleState schedule =
        await NotificationScheduleStore(preferences).loadFresh(reload: true);
    if (!mounted) return;
    setState(() {
      _permission = enabled;
      _channels = channels;
      _state = state;
      _schedule = schedule;
      _loading = false;
    });
  }

  Future<void> _sendTest() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final AppNumbers numbers = AppNumbers.fromPreferences(preferences);
    bool granted = await NotificationService.instance.areEnabled();
    if (!granted) {
      granted = await NotificationService.instance.requestPermission();
    }
    final bool episode = await NotificationService.instance.showLibraryEpisode(
      id: notificationIdFor('test:episode'),
      title: l10n.appName,
      body: numbers.text(l10n.episodeAvailableBanner(12)),
      coverUrl: '',
      route: AppRoutes.latest,
      highPriority: false,
    );
    final bool library = await NotificationService.instance.showLibraryEpisode(
      id: notificationIdFor('test:library'),
      title: l10n.appName,
      body: numbers.text(l10n.episodeAvailableBanner(5)),
      coverUrl: '',
      route: AppRoutes.latest,
      highPriority: true,
      watchLabel: l10n.watchNow,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = !granted
          ? 'الإذن غير ممنوح؛ لم يظهر الإشعار.'
          : (episode && library
                ? 'تم إرسال الإشعارين التجريبيين (عادي + مكتبة).'
                : 'تعذّر إرسال الإشعار التجريبي؛ راجع سجل التشخيص.');
    });
    await _load();
  }

  Future<void> _runCheck() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    try {
      if (!await NotificationService.instance.areEnabled()) {
        await NotificationService.instance.requestPermission();
      }
    } on Object catch (error) {
      DiagnosticsLog.instance.error('notify', error);
    }
    await NotificationRunner.checkNow(preferences);
    await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = 'انتهى الفحص. راجع النتيجة أدناه.';
    });
  }

  Future<void> _resetBaseline() async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    await NotificationSeenStore(preferences).reset();
    await preferences.remove(StorageKeys.notificationQueue);
    await _load();
    if (!mounted) return;
    setState(() {
      _message = 'أُعيد ضبط خط الأساس والحلقات المُشعَر بها.';
    });
  }

  Future<void> _shareReport() async {
    final String text = buildNotificationReportText(
      state: _state,
      schedule: _schedule,
      permissionGranted: _permission,
      channels: _channels,
      now: DateTime.now(),
    );
    try {
      await SharePlus.instance.share(
        ShareParams(text: text, subject: 'تقرير الإشعارات'),
      );
    } on Object {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      AppToast.success(
        context,
        AppLocalizations.of(context).sourceHealthCopied,
      );
    }
  }

  NotificationChannelStatus? _channelOf(String id) {
    for (final NotificationChannelStatus channel in _channels) {
      if (channel.id == id) return channel;
    }
    return null;
  }

  String _stamp(DateTime? time) {
    if (time == null) return '—';
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }

  String _resultLabel(String result, String errorType) {
    final String label = switch (result) {
      'success' => 'نجاح',
      'empty' => 'لا جديد',
      'baseline' => 'خط أساس',
      'queued' => 'في الانتظار (ساعات الهدوء)',
      'error' => 'خطأ',
      _ => 'لم يعمل بعد',
    };
    return errorType.isEmpty ? label : '$label ($errorType)';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final NotificationRunCounts? run = _state.lastRun;
    final DateTime? next = _schedule.registered && _state.lastRunAt != null
        ? _state.lastRunAt!.add(Duration(minutes: _schedule.intervalMinutes))
        : null;
    final String report = buildNotificationReportText(
      state: _state,
      schedule: _schedule,
      permissionGranted: _permission,
      channels: _channels,
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('تشخيص الإشعارات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: <Widget>[
                _section(theme, 'الإذن والقنوات'),
                _line(
                  theme,
                  'إذن الإشعارات',
                  _permission ? 'ممنوح' : 'غير ممنوح',
                  bad: !_permission,
                ),
                for (final String id in _expectedChannels)
                  _line(
                    theme,
                    id,
                    _channelStatusText(_channelOf(id)),
                    bad: _channelOf(id) == null || _channelOf(id)!.blocked,
                  ),
                _section(theme, 'المهمة الدورية'),
                _line(
                  theme,
                  'مسجّلة',
                  _schedule.registered ? 'نعم' : 'لا',
                  bad: !_schedule.registered,
                ),
                _line(
                  theme,
                  'الفاصل',
                  '${_schedule.intervalMinutes} دقيقة',
                ),
                _line(theme, 'عدد التشغيلات', '${_state.runs}'),
                _line(theme, 'آخر تشغيل', _stamp(_state.lastRunAt)),
                _line(
                  theme,
                  'آخر نتيجة',
                  _resultLabel(_state.lastResult, _state.lastErrorType),
                  bad: _state.lastResult == 'error',
                ),
                _line(theme, 'التشغيل المتوقع', _stamp(next)),
                _section(theme, 'آخر فحص'),
                _line(
                  theme,
                  'المصادر المفحوصة',
                  '${_state.sources.length}',
                ),
                for (final SourceRunStatus source in _state.sources)
                  _line(
                    theme,
                    source.label,
                    '${source.ok ? 'نجح' : 'فشل'} — ${source.items} عنصر',
                    bad: !source.ok,
                  ),
                if (run != null) ...<Widget>[
                  _line(theme, 'العناصر الموجودة', '${run.itemsFound}'),
                  _line(theme, 'العناصر الجديدة', '${run.itemsNew}'),
                  _line(
                    theme,
                    'مستبعدة (نوع المحتوى)',
                    '${run.filteredContentType} مصدر',
                  ),
                  _line(theme, 'مستبعدة (+18)', '${run.filteredAdult}'),
                  _line(
                    theme,
                    'مستبعدة (التصفح المتخفي)',
                    '${run.filteredIncognito}',
                  ),
                  _line(
                    theme,
                    'مستبعدة (مُشعَر بها سابقاً)',
                    '${run.filteredAlreadyNotified}',
                  ),
                  _line(
                    theme,
                    'مستبعدة (قبل خط الأساس)',
                    '${run.filteredBelowBaseline}',
                  ),
                  _line(
                    theme,
                    'الإشعارات المُرسلة',
                    '${run.notificationsPosted}',
                  ),
                ],
                if (_message != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      top: AppSpacing.sm,
                    ),
                    child: Text(
                      _message!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: _busy ? null : _sendTest,
                  icon: const Icon(AppIcons.bellRinging, size: 18),
                  label: const Text('إرسال إشعار تجريبي'),
                ),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _runCheck,
                  icon: const Icon(AppIcons.arrowClockwise, size: 18),
                  label: const Text('تشغيل الفحص الآن'),
                ),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _resetBaseline,
                  icon: const Icon(AppIcons.arrowCounterClockwise, size: 18),
                  label: const Text('إعادة ضبط خط الأساس'),
                ),
                const SizedBox(height: AppSpacing.xs),
                OutlinedButton.icon(
                  onPressed: _shareReport,
                  icon: const Icon(AppIcons.export, size: 18),
                  label: const Text('تصدير التقرير'),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: AppRadii.largeShape,
                  ),
                  child: SelectableText(
                    report,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  String _channelStatusText(NotificationChannelStatus? channel) {
    if (channel == null) return 'غير منشأة';
    return '${channel.blocked ? 'محظورة' : 'تعمل'} — الأهمية: '
        '${channel.importance}';
  }

  Widget _section(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        top: AppSpacing.md,
        bottom: AppSpacing.xs,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _line(ThemeData theme, String label, String value, {bool bad = false}) {
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: bad ? scheme.error : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
