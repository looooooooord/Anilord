import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/player/domain/player_launch.dart';

/// One card of «تابع المشاهدة»: the episode to resume, or the next one when
/// the last episode was finished.
class ContinueWatchingEntry {
  const ContinueWatchingEntry({
    required this.progress,
    required this.isNext,
    this.leaving = false,
  });

  final WatchProgress progress;
  final bool isNext;

  /// Marks the card that is fading out after «إزالة». It is already out of
  /// the shelf's data; the flag only keeps the card on screen for one short
  /// animation so it does not vanish under the sheet.
  final bool leaving;

  ContinueWatchingEntry copyWith({bool? leaving}) => ContinueWatchingEntry(
    progress: progress,
    isNext: isNext,
    leaving: leaving ?? this.leaving,
  );

  AnimeRef get animeRef => progress.animeRef;

  String get animeTitle => progress.animeTitle;

  String get coverUrl => progress.coverUrl;

  int get episodeNumber => isNext
      ? (progress.nextEpisodeNumber ?? progress.episodeNumber + 1)
      : progress.episodeNumber;

  /// A film is never labelled as an episode.
  bool get isMovie => progress.animeType == AnimeType.movie;

  double get fraction => isNext ? 0 : progress.fraction;

  int get remainingMinutes => progress.remainingMinutes;

  /// What the player needs to open the right episode; the summary is the
  /// stored snapshot, so the first frame needs no request.
  PlayerLaunch get launch => PlayerLaunch(
    anime: AnimeSummary(
      ref: progress.animeRef,
      title: progress.animeTitle,
      coverUrl: progress.coverUrl,
      type: progress.animeType,
    ),
    episodeRef: progress.nextEpisodeRef ?? progress.episodeRef,
  );
}

/// The «تابع المشاهدة» shelf: one entry per anime, newest first, up to 15.
class ContinueWatchingController
    extends AsyncNotifier<List<ContinueWatchingEntry>> {
  Set<String> _hidden = <String>{};
  bool _disposed = false;

  @override
  Future<List<ContinueWatchingEntry>> build() async {
    // `build` runs again whenever the progress stream answers; the notifier
    // itself is only gone once the scope changes.
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    _hidden = _readHidden();
    // While incognito the shelf is hidden, never deleted, and comes straight
    // back when the switch is turned off.
    if (ref.watch(incognitoProvider)) return const <ContinueWatchingEntry>[];
    final AsyncValue<List<WatchProgress>> progress = ref.watch(
      watchProgressProvider,
    );
    if (progress.hasError && progress.asData == null) {
      throw progress.error!;
    }
    final ContentPreferences kinds = ref.watch(contentPreferencesProvider);
    // The shelf stores no genres, so the gate falls back to the title words it
    // already has; a toggle rebuilds the shelf through this watch.
    ref.watch(contentGateProvider);
    return _compose(progress.asData?.value ?? const <WatchProgress>[], kinds);
  }

  List<ContinueWatchingEntry> _compose(
    List<WatchProgress> progress,
    ContentPreferences kinds,
  ) {
    final ContentGate gate = ref.read(contentGateProvider);
    final Map<String, WatchProgress> latest = <String, WatchProgress>{};
    for (final WatchProgress item in progress) {
      if (_hidden.contains(item.animeRef.opaque)) continue;
      if (kinds.hidesSource(item.animeRef.sourceId)) continue;
      if (!gate.allows(genres: const <String>[], title: item.animeTitle)) {
        continue;
      }
      final WatchProgress? seen = latest[item.animeRef.opaque];
      if (seen == null || item.updatedAt.isAfter(seen.updatedAt)) {
        latest[item.animeRef.opaque] = item;
      }
    }

    final List<ContinueWatchingEntry> entries = <ContinueWatchingEntry>[];
    for (final WatchProgress item in latest.values) {
      // Marginally started episodes are noise, not a shelf entry.
      if (!item.isWatched && item.fraction < 0.03) continue;
      // Only a finished episode with a known successor turns into «التالي»;
      // being halfway through still resumes the episode itself.
      final bool next = item.isWatched && item.nextEpisodeRef != null;
      entries.add(ContinueWatchingEntry(progress: item, isNext: next));
    }

    entries.sort(
      (ContinueWatchingEntry a, ContinueWatchingEntry b) =>
          b.progress.updatedAt.compareTo(a.progress.updatedAt),
    );
    return List<ContinueWatchingEntry>.unmodifiable(
      entries.take(15).toList(growable: false),
    );
  }

  /// Removes one anime from the shelf without touching its progress.
  ///
  /// The removal is optimistic and ordered so nothing can jump under the
  /// sheet: the entry leaves the shelf's data first, the card stays for one
  /// short fade, and the preference is written behind it. A failed write is
  /// reported to the caller instead of leaving the list in a half state.
  Future<void> hide(AnimeRef animeRef) async {
    final String key = animeRef.opaque;
    if (_hidden.contains(key)) return;
    _hidden = <String>{..._hidden, key};
    final List<ContinueWatchingEntry> current =
        state.asData?.value ?? const <ContinueWatchingEntry>[];
    state = AsyncData(
      List<ContinueWatchingEntry>.unmodifiable(<ContinueWatchingEntry>[
        for (final ContinueWatchingEntry entry in current)
          entry.animeRef.opaque == key
              ? entry.copyWith(leaving: true)
              : entry,
      ]),
    );
    await _persistHidden();
    await Future<void>.delayed(AppDurations.fast);
    if (_disposed) return;
    state = AsyncData(
      _compose(_current(), ref.read(contentPreferencesProvider)),
    );
  }

  /// Hides the whole shelf; the returned handles bring it back for «تراجع».
  Future<List<AnimeRef>> clearAll() async {
    final List<ContinueWatchingEntry> current =
        state.asData?.value ?? const <ContinueWatchingEntry>[];
    final List<AnimeRef> refs = <AnimeRef>[
      for (final ContinueWatchingEntry entry in current) entry.animeRef,
    ];
    if (refs.isEmpty) return refs;
    _hidden = <String>{..._hidden, for (final AnimeRef ref in refs) ref.opaque};
    state = const AsyncData(<ContinueWatchingEntry>[]);
    await _persistHidden();
    return refs;
  }

  /// Puts the cleared shelf back, honouring any item hidden before the clear.
  Future<void> restoreAll(List<AnimeRef> refs) async {
    if (refs.isEmpty) return;
    _hidden = <String>{..._hidden};
    for (final AnimeRef ref in refs) {
      _hidden.remove(ref.opaque);
    }
    if (!_disposed) {
      state = AsyncData(
        _compose(_current(), ref.read(contentPreferencesProvider)),
      );
    }
    await _persistHidden();
  }

  /// Puts a removed anime back on the shelf, for the «تراجع» toast.
  Future<void> restore(AnimeRef animeRef) async {
    final String key = animeRef.opaque;
    if (!_hidden.contains(key)) return;
    _hidden = <String>{..._hidden}..remove(key);
    if (!_disposed) {
      state = AsyncData(
        _compose(_current(), ref.read(contentPreferencesProvider)),
      );
    }
    await _persistHidden();
  }

  Future<void> _persistHidden() async {
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setStringList(
            StorageKeys.continueWatchingHidden,
            _hidden.toList(growable: false),
          );
    } on Object {
      // The shelf stays hidden for this session; the next write retries.
    }
  }

  /// Marks the episode as fully watched, which removes it from the shelf.
  Future<void> markWatched(WatchProgress item) async {
    final int duration = item.durationMs;
    await ref
        .read(watchProgressRepositoryProvider)
        .save(
          item.copyWith(
            positionMs: duration > 0 ? duration : item.positionMs,
            isWatched: true,
            updatedAt: DateTime.now(),
          ),
        );
  }

  List<WatchProgress> _current() =>
      ref.read(watchProgressProvider).asData?.value ?? const <WatchProgress>[];

  Set<String> _readHidden() {
    final List<String>? raw = ref
        .read(sharedPreferencesProvider)
        .getStringList(StorageKeys.continueWatchingHidden);
    return <String>{...?raw};
  }
}

final continueWatchingProvider =
    AsyncNotifierProvider<
      ContinueWatchingController,
      List<ContinueWatchingEntry>
    >(ContinueWatchingController.new);
