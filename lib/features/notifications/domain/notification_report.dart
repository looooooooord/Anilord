import 'dart:convert';

import 'package:flutter/foundation.dart';

/// One notification channel as the system currently reports it.
@immutable
class NotificationChannelStatus {
  const NotificationChannelStatus({
    required this.id,
    required this.name,
    required this.importance,
    required this.blocked,
    required this.exists,
  });

  final String id;
  final String name;

  /// The importance name reported by the system, e.g. `high`.
  final String importance;

  /// True when the user turned the channel off.
  final bool blocked;

  /// False for a channel the app expects but that was never created.
  final bool exists;
}

/// One catalogue's answer in the last check, without its internal id/name.
/// Only «مصدر 1», «مصدر 2» … ever leave the app.
@immutable
class SourceRunStatus {
  const SourceRunStatus({
    required this.label,
    required this.ok,
    required this.items,
  });

  final String label;
  final bool ok;
  final int items;

  Map<String, Object?> toJson() => <String, Object?>{
    'label': label,
    'ok': ok,
    'items': items,
  };

  static SourceRunStatus fromJson(Map<String, Object?> json) => SourceRunStatus(
    label: json['label']?.toString() ?? '',
    ok: json['ok'] == true,
    items: (json['items'] as num?)?.toInt() ?? 0,
  );
}

/// The numbers of one check.
@immutable
class NotificationRunCounts {
  const NotificationRunCounts({
    this.itemsFound = 0,
    this.itemsNew = 0,
    this.filteredContentType = 0,
    this.filteredAdult = 0,
    this.filteredIncognito = 0,
    this.filteredAlreadyNotified = 0,
    this.filteredBelowBaseline = 0,
    this.notificationsPosted = 0,
  });

  final int itemsFound;
  final int itemsNew;

  /// How many catalogues were skipped because of the content-type choice.
  final int filteredContentType;
  final int filteredAdult;
  final int filteredIncognito;
  final int filteredAlreadyNotified;
  final int filteredBelowBaseline;
  final int notificationsPosted;

  Map<String, Object?> toJson() => <String, Object?>{
    'itemsFound': itemsFound,
    'itemsNew': itemsNew,
    'filteredContentType': filteredContentType,
    'filteredAdult': filteredAdult,
    'filteredIncognito': filteredIncognito,
    'filteredAlreadyNotified': filteredAlreadyNotified,
    'filteredBelowBaseline': filteredBelowBaseline,
    'notificationsPosted': notificationsPosted,
  };

  static NotificationRunCounts fromJson(Map<String, Object?> json) {
    int pick(String key) => (json[key] as num?)?.toInt() ?? 0;
    return NotificationRunCounts(
      itemsFound: pick('itemsFound'),
      itemsNew: pick('itemsNew'),
      filteredContentType: pick('filteredContentType'),
      filteredAdult: pick('filteredAdult'),
      filteredIncognito: pick('filteredIncognito'),
      filteredAlreadyNotified: pick('filteredAlreadyNotified'),
      filteredBelowBaseline: pick('filteredBelowBaseline'),
      notificationsPosted: pick('notificationsPosted'),
    );
  }
}

/// What the diagnostics page and the exported report show about the last run.
@immutable
class NotificationDiagnosticsState {
  const NotificationDiagnosticsState({
    this.runs = 0,
    this.lastRunAt,
    this.lastResult = '',
    this.lastErrorType = '',
    this.lastTrigger = '',
    this.lastRun,
    this.sources = const <SourceRunStatus>[],
  });

  /// How many checks ran since the install.
  final int runs;
  final DateTime? lastRunAt;

  /// `success`, `empty`, `baseline`, `queued` or `error`.
  final String lastResult;

  /// The error class name only, never a message with a URL or a source name.
  final String lastErrorType;

  /// `app` (opened/resumed) or `background` (periodic task/flush).
  final String lastTrigger;

  final NotificationRunCounts? lastRun;
  final List<SourceRunStatus> sources;

  Map<String, Object?> toJson() => <String, Object?>{
    'runs': runs,
    'lastRunAt': lastRunAt?.toIso8601String(),
    'lastResult': lastResult,
    'lastErrorType': lastErrorType,
    'lastTrigger': lastTrigger,
    'lastRun': lastRun?.toJson(),
    'sources': <Map<String, Object?>>[
      for (final SourceRunStatus source in sources) source.toJson(),
    ],
  };

  static NotificationDiagnosticsState? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Map<String, Object?> map = <String, Object?>{
        for (final MapEntry<Object?, Object?> entry in decoded.entries)
          entry.key.toString(): entry.value,
      };
      final Object? run = map['lastRun'];
      final Object? sources = map['sources'];
      return NotificationDiagnosticsState(
        runs: (map['runs'] as num?)?.toInt() ?? 0,
        lastRunAt: DateTime.tryParse(map['lastRunAt']?.toString() ?? ''),
        lastResult: map['lastResult']?.toString() ?? '',
        lastErrorType: map['lastErrorType']?.toString() ?? '',
        lastTrigger: map['lastTrigger']?.toString() ?? '',
        lastRun: run is Map
            ? NotificationRunCounts.fromJson(<String, Object?>{
                for (final MapEntry<Object?, Object?> entry in run.entries)
                  entry.key.toString(): entry.value,
              })
            : null,
        sources: <SourceRunStatus>[
          if (sources is List)
            for (final Object? item in sources)
              if (item is Map)
                SourceRunStatus.fromJson(<String, Object?>{
                  for (final MapEntry<Object?, Object?> entry in item.entries)
                    entry.key.toString(): entry.value,
                }),
        ],
      );
    } on Object {
      return null;
    }
  }
}

/// Whether the periodic task is registered and with which interval.
@immutable
class NotificationScheduleState {
  const NotificationScheduleState({
    this.registered = false,
    this.intervalMinutes = 20,
    this.registeredAt,
  });

  final bool registered;
  final int intervalMinutes;
  final DateTime? registeredAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'registered': registered,
    'intervalMinutes': intervalMinutes,
    'registeredAt': registeredAt?.toIso8601String(),
  };

  static NotificationScheduleState tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const NotificationScheduleState();
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return const NotificationScheduleState();
      return NotificationScheduleState(
        registered: decoded['registered'] == true,
        intervalMinutes: (decoded['intervalMinutes'] as num?)?.toInt() ?? 20,
        registeredAt: DateTime.tryParse(
          decoded['registeredAt']?.toString() ?? '',
        ),
      );
    } on Object {
      return const NotificationScheduleState();
    }
  }
}

/// The short text the user can copy from the diagnostics page and send back.
/// It holds no source names, titles, URLs or account data.
String buildNotificationReportText({
  required NotificationDiagnosticsState state,
  required NotificationScheduleState schedule,
  required bool permissionGranted,
  required List<NotificationChannelStatus> channels,
  required DateTime now,
}) {
  String stamp(DateTime? time) {
    if (time == null) return '—';
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }

  String resultLabel(String result, String errorType) {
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

  final DateTime? next = schedule.registered && state.lastRunAt != null
      ? state.lastRunAt!.add(Duration(minutes: schedule.intervalMinutes))
      : null;
  final StringBuffer out = StringBuffer()
    ..writeln('تقرير الإشعارات — ${stamp(now)}')
    ..writeln('الإذن: ${permissionGranted ? 'ممنوح' : 'غير ممنوح'}');
  out.writeln('القنوات:');
  for (final NotificationChannelStatus channel in channels) {
    out.writeln(
      '  ${channel.id} | الأهمية=${channel.importance} | '
      '${channel.blocked ? 'محظورة' : 'تعمل'}'
      '${channel.exists ? '' : ' | غير منشأة'}',
    );
  }
  out
    ..writeln(
      'المهمة الدورية: ${schedule.registered ? 'مسجّلة' : 'غير مسجّلة'} '
      '(كل ${schedule.intervalMinutes} دقيقة)',
    )
    ..writeln('آخر تسجيل للمهمة: ${stamp(schedule.registeredAt)}')
    ..writeln('عدد التشغيلات: ${state.runs}')
    ..writeln(
      'آخر تشغيل: ${stamp(state.lastRunAt)}'
      '${state.lastTrigger.isEmpty ? '' : ' (${state.lastTrigger})'}',
    )
    ..writeln(
      'آخر نتيجة: ${resultLabel(state.lastResult, state.lastErrorType)}',
    )
    ..writeln('التشغيل المتوقع: ${stamp(next)}');
  final NotificationRunCounts? run = state.lastRun;
  if (run != null) {
    out
      ..writeln('المصادر المفحوصة: ${state.sources.length}');
    for (final SourceRunStatus source in state.sources) {
      out.writeln(
        '  ${source.label}: ${source.ok ? 'نجح' : 'فشل'} — ${source.items} عنصر',
      );
    }
    out
      ..writeln('العناصر الموجودة: ${run.itemsFound}')
      ..writeln('العناصر الجديدة: ${run.itemsNew}')
      ..writeln('مصادر مستبعدة (نوع المحتوى): ${run.filteredContentType}')
      ..writeln('مستبعدة (+18): ${run.filteredAdult}')
      ..writeln('مستبعدة (التصفح المتخفي): ${run.filteredIncognito}')
      ..writeln('مستبعدة (مُشعَر بها سابقاً): ${run.filteredAlreadyNotified}')
      ..writeln('مستبعدة (قبل خط الأساس): ${run.filteredBelowBaseline}')
      ..writeln('الإشعارات المُرسلة: ${run.notificationsPosted}');
  } else {
    out.writeln('لا نتائج مفصّلة بعد.');
  }
  return out.toString().trimRight();
}
