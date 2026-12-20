import 'dart:math' as math;

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/features/watch_stats/domain/watch_stats_models.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

enum _Period { week, month, all }

class WatchStatsScreen extends ConsumerStatefulWidget {
  const WatchStatsScreen({super.key});

  @override
  ConsumerState<WatchStatsScreen> createState() => _WatchStatsScreenState();
}

class _WatchStatsScreenState extends ConsumerState<WatchStatsScreen> {
  _Period _period = _Period.week;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<DailyWatchStats>> dailyAsync = ref.watch(
      watchStatsDailyProvider,
    );
    final AsyncValue<WatchStatsTotals> totalsAsync = ref.watch(
      watchStatsTotalsProvider,
    );

    final List<DailyWatchStats> daily = dailyAsync.asData?.value ?? const [];
    final WatchStatsTotals totals =
        totalsAsync.asData?.value ?? const WatchStatsTotals();
    final libraryEntries =
        ref.watch(libraryEntriesProvider).asData?.value ?? const [];
    final progressList =
        ref.watch(watchProgressProvider).asData?.value ?? const [];
    final completedRefs = <AnimeRef>{
      for (final e in libraryEntries)
        if (e.section == LibrarySection.completed) e.animeRef,
    };
    final inProgressRefs = <AnimeRef>{};
    for (final e in libraryEntries) {
      if (e.section == LibrarySection.watching) inProgressRefs.add(e.animeRef);
    }
    for (final p in progressList) {
      if (!completedRefs.contains(p.animeRef)) inProgressRefs.add(p.animeRef);
    }
    final int completedCount = completedRefs.length;
    final int inProgressCount = inProgressRefs.length - completedRefs.length;

    final _StatsData data = _StatsData.compute(
      period: _period,
      daily: daily,
      totals: totals,
      now: DateTime.now(),
      isArabic: Localizations.localeOf(context).languageCode == 'ar',
      numbers: appNumbersOf(context),
      completed: completedCount,
      inProgress: inProgressCount < 0 ? 0 : inProgressCount,
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.watchStatsTitle)),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: <Widget>[
            _PeriodControl(
              value: _period,
              onChanged: (_Period value) => setState(() => _period = value),
            ),
            const SizedBox(height: AppSpacing.md),
            if (data.hasData) ...<Widget>[
              _MainCards(data: data),
              const SizedBox(height: AppSpacing.md),
              _StreakCard(data: data, totals: totals),
              const SizedBox(height: AppSpacing.md),
              _ActivityChart(data: data),
              const SizedBox(height: AppSpacing.md),
              _GenresChart(data: data),
              const SizedBox(height: AppSpacing.md),
              _MostWatched(data: data),
              const SizedBox(height: AppSpacing.md),
              _Facts(data: data),
            ] else
              _EmptyState(),
          ],
        ),
      ),
    );
  }
}

class _StatsData {
  _StatsData({
    required this.hasData,
    required this.totalSeconds,
    required this.episodes,
    required this.completed,
    required this.inProgress,
    required this.currentStreak,
    required this.longestStreak,
    required this.weekDots,
    required this.activityBars,
    required this.activityLabels,
    required this.isHours,
    required this.genreSlices,
    required this.mostWatched,
    required this.averagePerDay,
    required this.topHourBucket,
    required this.topWeekday,
    required this.topGenreName,
    required this.topGenrePercent,
  });

  final bool hasData;
  final int totalSeconds;
  final int episodes;
  final int completed;
  final int inProgress;
  final int currentStreak;
  final int longestStreak;
  final List<bool> weekDots;
  final List<double> activityBars;
  final List<String> activityLabels;
  final bool isHours;
  final List<_GenreSlice> genreSlices;
  final List<_AnimeTime> mostWatched;
  final int averagePerDay;
  final int topHourBucket;
  final String topWeekday;
  final String topGenreName;
  final double topGenrePercent;

  static _StatsData compute({
    required _Period period,
    required List<DailyWatchStats> daily,
    required WatchStatsTotals totals,
    required DateTime now,
    required bool isArabic,
    required AppNumbers numbers,
    int completed = 0,
    int inProgress = 0,
  }) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    List<DailyWatchStats> scoped = <DailyWatchStats>[];
    if (period == _Period.week) {
      // week start: Saturday for Arabic, Monday for English
      int daysSinceStart;
      if (isArabic) {
        // Saturday=6 in DateTime.weekday (Mon=1..Sun=7).
        daysSinceStart = (now.weekday - 6 + 7) % 7;
      } else {
        daysSinceStart = (now.weekday - 1) % 7;
      }
      final DateTime start = today.subtract(Duration(days: daysSinceStart));
      scoped = daily
          .where((d) => !d.date.isBefore(start) && !d.date.isAfter(today))
          .toList();
    } else if (period == _Period.month) {
      scoped = daily
          .where((d) => d.date.year == now.year && d.date.month == now.month)
          .toList();
    } else {
      scoped = daily;
    }

    int totalSeconds = 0;
    int episodes = 0;
    final Map<String, int> animeAgg = <String, int>{};
    final Map<String, AnimeWatchTime> animeInfo = <String, AnimeWatchTime>{};
    final Map<String, int> genreAgg = <String, int>{};
    final List<int> hourAgg = List<int>.filled(24, 0);
    final Map<int, int> weekdayAgg = <int, int>{};

    for (final DailyWatchStats d in scoped) {
      totalSeconds += d.watchedSeconds;
      episodes += d.episodes;
      for (final MapEntry<String, AnimeWatchTime> e in d.animeSeconds.entries) {
        animeAgg[e.key] = (animeAgg[e.key] ?? 0) + e.value.seconds;
        animeInfo[e.key] = e.value;
      }
      for (final MapEntry<String, int> e in d.genreSeconds.entries) {
        genreAgg[e.key] = (genreAgg[e.key] ?? 0) + e.value;
      }
      for (int h = 0; h < 24; h++) {
        if (h < d.hourSeconds.length) hourAgg[h] += d.hourSeconds[h];
      }
      weekdayAgg[d.date.weekday] =
          (weekdayAgg[d.date.weekday] ?? 0) + d.watchedSeconds;
    }

    if (period == _Period.all) {
      // Use totals for all-time aggregates to include folded days.
      totalSeconds = totals.totalWatchedSeconds;
      // episodes from totals unique
      episodes = totals.uniqueEpisodes;
      // anime
      animeAgg.clear();
      animeInfo.clear();
      for (final MapEntry<String, AnimeWatchTime> e
          in totals.animeSeconds.entries) {
        animeAgg[e.key] = e.value.seconds;
        animeInfo[e.key] = e.value;
      }
      genreAgg
        ..clear()
        ..addAll(totals.genreSeconds);
      for (int h = 0; h < 24; h++) {
        hourAgg[h] = h < totals.hourSeconds.length ? totals.hourSeconds[h] : 0;
      }
    }

    final bool hasData = totalSeconds > 0 || episodes > 0;

    // week dots
    int daysSinceStart;
    if (isArabic) {
      daysSinceStart = (now.weekday - 6 + 7) % 7;
    } else {
      daysSinceStart = (now.weekday - 1) % 7;
    }
    final DateTime weekStart = today.subtract(Duration(days: daysSinceStart));
    final List<bool> weekDots = <bool>[];
    for (int i = 0; i < 7; i++) {
      final DateTime day = weekStart.add(Duration(days: i));
      final DailyWatchStats? d = daily
          .where((x) => _sameDay(x.date, day))
          .firstOrNull;
      weekDots.add((d?.watchedSeconds ?? 0) >= 300);
    }

    // activity bars
    final List<double> bars = <double>[];
    final List<String> labels = <String>[];
    bool isHours = false;
    if (period == _Period.week) {
      final int ds = isArabic
          ? (now.weekday - 6 + 7) % 7
          : (now.weekday - 1) % 7;
      final DateTime ws = today.subtract(Duration(days: ds));
      for (int i = 0; i < 7; i++) {
        final DateTime day = ws.add(Duration(days: i));
        final DailyWatchStats? d = daily
            .where((x) => _sameDay(x.date, day))
            .firstOrNull;
        bars.add(((d?.watchedSeconds ?? 0) / 60.0));
        labels.add(numbers.date(day, pattern: 'E'));
      }
    } else if (period == _Period.month) {
      final int daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      for (int day = 1; day <= daysInMonth; day++) {
        final DateTime d = DateTime(now.year, now.month, day);
        final DailyWatchStats? rec = daily
            .where((x) => _sameDay(x.date, d))
            .firstOrNull;
        bars.add(((rec?.watchedSeconds ?? 0) / 60.0));
        labels.add(numbers.integer(day));
      }
    } else {
      isHours = true;
      // last 12 months
      for (int i = 11; i >= 0; i--) {
        final DateTime m = DateTime(now.year, now.month - i, 1);
        int secs = 0;
        for (final DailyWatchStats d in daily) {
          if (d.date.year == m.year && d.date.month == m.month) {
            secs += d.watchedSeconds;
          }
        }
        bars.add(secs / 3600.0);
        labels.add(numbers.date(m, pattern: 'MMM'));
      }
    }

    // genres top5 + other
    final List<MapEntry<String, int>> genreEntries = genreAgg.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final List<_GenreSlice> slices = <_GenreSlice>[];
    int otherSeconds = 0;
    for (int i = 0; i < genreEntries.length; i++) {
      if (i < 5) {
        slices.add(_GenreSlice(genreEntries[i].key, genreEntries[i].value));
      } else {
        otherSeconds += genreEntries[i].value;
      }
    }
    if (otherSeconds > 0) {
      slices.add(_GenreSlice('other', otherSeconds));
    }
    final String topGenreName = slices.isNotEmpty ? slices.first.genre : '';
    final double topGenrePercent = (totalSeconds > 0 && slices.isNotEmpty)
        ? slices.first.seconds / totalSeconds
        : 0;

    // most watched anime top5
    final List<MapEntry<String, int>> animeEntries = animeAgg.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final List<_AnimeTime> mostWatched = <_AnimeTime>[];
    for (int i = 0; i < animeEntries.length && i < 5; i++) {
      final AnimeWatchTime info = animeInfo[animeEntries[i].key]!;
      mostWatched.add(_AnimeTime(info, animeEntries[i].value));
    }

    // facts
    int daysInPeriod;
    if (period == _Period.week) {
      daysInPeriod = 7;
    } else if (period == _Period.month) {
      daysInPeriod = DateTime(now.year, now.month + 1, 0).day;
    } else {
      daysInPeriod = daily.isEmpty ? 1 : daily.length;
      if (daysInPeriod < 1) daysInPeriod = 1;
    }
    final int averagePerDay = (totalSeconds / daysInPeriod).round();

    // top hour bucket
    int topHour = 0;
    int topHourSeconds = 0;
    for (int h = 0; h < 24; h++) {
      if (hourAgg[h] > topHourSeconds) {
        topHourSeconds = hourAgg[h];
        topHour = h;
      }
    }
    int bucket;
    if (topHour >= 5 && topHour < 12) {
      bucket = 0;
    } else if (topHour >= 12 && topHour < 17) {
      bucket = 1;
    } else if (topHour >= 17 && topHour < 21) {
      bucket = 2;
    } else {
      bucket = 3;
    }

    // top weekday
    String topWeekday = '';
    if (weekdayAgg.isNotEmpty) {
      final int topWd = weekdayAgg.entries
          .reduce((a, b) => a.value >= b.value ? a : b)
          .key;
      topWeekday = numbers.date(
        DateTime(2024, 1, topWd == 7 ? 7 : topWd),
        pattern: 'EEEE',
      );
    }

    return _StatsData(
      hasData: hasData,
      totalSeconds: totalSeconds,
      episodes: episodes,
      completed: completed,
      inProgress: inProgress,
      currentStreak: totals.currentStreak,
      longestStreak: totals.longestStreak,
      weekDots: weekDots,
      activityBars: bars,
      activityLabels: labels,
      isHours: isHours,
      genreSlices: slices,
      mostWatched: mostWatched,
      averagePerDay: averagePerDay,
      topHourBucket: bucket,
      topWeekday: topWeekday,
      topGenreName: topGenreName,
      topGenrePercent: topGenrePercent,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _GenreSlice {
  _GenreSlice(this.genre, this.seconds);
  final String genre;
  final int seconds;
}

class _AnimeTime {
  _AnimeTime(this.info, this.seconds);
  final AnimeWatchTime info;
  final int seconds;
}

// UI widgets below...

class _PeriodControl extends StatelessWidget {
  const _PeriodControl({required this.value, required this.onChanged});
  final _Period value;
  final ValueChanged<_Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final labels = <_Period, String>{
      _Period.week: l10n.watchStatsThisWeek,
      _Period.month: l10n.watchStatsThisMonth,
      _Period.all: l10n.watchStatsAllTime,
    };
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: _Period.values.map((_Period p) {
          final bool selected = p == value;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(p),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(
                  labels[p]!,
                  style: TextStyle(
                    color: selected
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _MainCards extends StatelessWidget {
  const _MainCards({required this.data});
  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final items = <_CardItem>[
      _CardItem(
        icon: PhosphorIconsRegular.clock,
        value: _formatDuration(data.totalSeconds, l10n, numbers),
        label: l10n.watchStatsWatchTime,
      ),
      _CardItem(
        icon: PhosphorIconsRegular.playCircle,
        value: numbers.count(data.episodes),
        label: l10n.watchStatsEpisodesWatched,
      ),
      _CardItem(
        icon: PhosphorIconsRegular.checkCircle,
        value: numbers.count(data.completed),
        label: l10n.watchStatsCompleted,
      ),
      _CardItem(
        icon: PhosphorIconsRegular.play,
        value: numbers.count(data.inProgress),
        label: l10n.watchStatsInProgress,
      ),
    ];
    return GridView.count(
      crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
      childAspectRatio: 1.3,
      children: items.map((_CardItem item) => _StatCard(item: item)).toList(),
    );
  }
}

class _CardItem {
  _CardItem({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.item});
  final _CardItem item;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(item.icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.value,
            style: AppTextStyles.numeric(
              Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            item.label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _StreakCard extends StatelessWidget {
  const _StreakCard({required this.data, required this.totals});
  final _StatsData data;
  final WatchStatsTotals totals;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                PhosphorIconsFill.fire,
                color: Color(0xFFE50914),
                size: 32,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${data.currentStreak}',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                l10n.watchStatsLongestStreak(data.longestStreak),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List<Widget>.generate(7, (int i) {
              final bool watched = i < data.weekDots.length && data.weekDots[i];
              final DateTime now = DateTime.now();
              final int todayIndex = isArabic
                  ? (now.weekday - 6 + 7) % 7
                  : (now.weekday - 1) % 7;
              final bool isToday = i == todayIndex;
              return Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: watched ? const Color(0xFFE50914) : Colors.transparent,
                  border: Border.all(
                    color: watched
                        ? const Color(0xFFE50914)
                        : scheme.outlineVariant,
                  ),
                ),
                child: isToday
                    ? Container(
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.onSurface,
                            width: 1.5,
                          ),
                        ),
                      )
                    : null,
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _ActivityChart extends StatelessWidget {
  const _ActivityChart({required this.data});
  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double maxVal = data.activityBars.isEmpty
        ? 1
        : data.activityBars.reduce(math.max);
    return Container(
      height: 220,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: BarChart(
        BarChartData(
          maxY: maxVal == 0 ? 1 : maxVal * 1.2,
          barGroups: List<BarChartGroupData>.generate(
            data.activityBars.length,
            (int i) {
              final bool isToday =
                  i == data.activityBars.length - 1 && !_isAllTime(data);
              final Color color = isToday
                  ? const Color(0xFFE50914)
                  : scheme.onSurfaceVariant.withValues(alpha: 0.5);
              return BarChartGroupData(
                x: i,
                barRods: <BarChartRodData>[
                  BarChartRodData(
                    toY: data.activityBars[i],
                    color: color,
                    width: 8,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ],
              );
            },
          ),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (double value, TitleMeta meta) {
                  final int i = value.toInt();
                  if (i < 0 || i >= data.activityLabels.length) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    appNumbersOf(context).text(data.activityLabels[i]),
                    style: TextStyle(
                      fontSize: 9,
                      color: scheme.onSurfaceVariant,
                    ),
                  );
                },
              ),
            ),
          ),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
        ),
      ),
    );
  }

  bool _isAllTime(_StatsData data) => data.isHours;
}

class _GenresChart extends StatelessWidget {
  const _GenresChart({required this.data});
  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    if (data.genreSlices.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.watchStatsTopGenre,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 180,
            child: PieChart(
              PieChartData(
                sections: List<PieChartSectionData>.generate(
                  data.genreSlices.length,
                  (int i) {
                    final _GenreSlice slice = data.genreSlices[i];
                    final Color color = i == 0
                        ? const Color(0xFFE50914)
                        : i == data.genreSlices.length - 1 &&
                              slice.genre == 'other'
                        ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                        : Color.lerp(
                            const Color(0xFFE50914),
                            scheme.onSurfaceVariant,
                            (i + 1) / (data.genreSlices.length + 1),
                          )!;
                    return PieChartSectionData(
                      value: slice.seconds.toDouble(),
                      color: color,
                      title: '',
                      radius: 50,
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ...data.genreSlices.map((_GenreSlice slice) {
            final int idx = data.genreSlices.indexOf(slice);
            final Color color = idx == 0
                ? const Color(0xFFE50914)
                : slice.genre == 'other'
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : Color.lerp(
                    const Color(0xFFE50914),
                    scheme.onSurfaceVariant,
                    (idx + 1) / (data.genreSlices.length + 1),
                  )!;
            final String name = slice.genre == 'other'
                ? l10n.watchStatsOther
                : slice.genre;
            final double pct = data.totalSeconds > 0
                ? slice.seconds / data.totalSeconds
                : 0;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: <Widget>[
                  Container(width: 10, height: 10, color: color),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: Text(name)),
                  Text(appNumbersOf(context).percent(pct)),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _formatDuration(slice.seconds, l10n, appNumbersOf(context)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _MostWatched extends StatelessWidget {
  const _MostWatched({required this.data});
  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    if (data.mostWatched.isEmpty) return const SizedBox.shrink();
    final int maxSeconds = data.mostWatched.first.seconds;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.watchStatsMostWatched,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          ...data.mostWatched.map((_AnimeTime item) {
            final double progress = maxSeconds > 0
                ? item.seconds / maxSeconds
                : 0;
            final bool isFirst = item == data.mostWatched.first;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: (item.info.coverUrl.isNotEmpty)
                        ? Image.network(
                            item.info.coverUrl,
                            width: 32,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => Container(
                              width: 32,
                              height: 48,
                              color: scheme.surfaceContainerHighest,
                            ),
                          )
                        : Container(
                            width: 32,
                            height: 48,
                            color: scheme.surfaceContainerHighest,
                          ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.info.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        LinearProgressIndicator(
                          value: progress,
                          color: isFirst
                              ? const Color(0xFFE50914)
                              : scheme.onSurfaceVariant,
                          backgroundColor: scheme.onSurface.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _formatDuration(
                      item.seconds,
                      AppLocalizations.of(context),
                      appNumbersOf(context),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts({required this.data});
  final _StatsData data;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<String> bucketLabels = <String>[
      l10n.watchStatsMorning,
      l10n.watchStatsAfternoon,
      l10n.watchStatsEvening,
      l10n.watchStatsNight,
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          _FactRow(
            icon: PhosphorIconsRegular.chartBar,
            label: l10n.watchStatsAveragePerDay,
            value: _formatDuration(
              data.averagePerDay,
              l10n,
              appNumbersOf(context),
            ),
          ),
          _FactRow(
            icon: PhosphorIconsRegular.clock,
            label: l10n.watchStatsMostWatchedTime,
            value: bucketLabels[data.topHourBucket],
          ),
          if (data.topWeekday.isNotEmpty)
            _FactRow(
              icon: PhosphorIconsRegular.calendar,
              label: l10n.watchStatsMostActiveDay,
              value: data.topWeekday,
            ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(label)),
          Text(
            value,
            style: AppTextStyles.numeric(
              const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: Column(
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.chartBar,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.watchStatsEmpty,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _formatDuration(int seconds, AppLocalizations l10n, AppNumbers numbers) {
  if (seconds < 3600) {
    return numbers.text(l10n.durationMinutesShort((seconds / 60).round()));
  }
  final int h = seconds ~/ 3600;
  final int m = (seconds % 3600) ~/ 60;
  if (m == 0) return numbers.text(l10n.durationHoursShort(h));
  return numbers.text(l10n.durationHoursMinutes(h, m));
}
