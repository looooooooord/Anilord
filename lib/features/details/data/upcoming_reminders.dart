import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/utils/preferences.dart';

/// The titles the reader asked to be told about when they become available.
///
/// The reminder is a stored handle only: the details page compares it with the
/// live status, so a title that is still upcoming keeps its bell and one that
/// has arrived is released exactly once.
class UpcomingRemindersController extends Notifier<Set<String>> {
  static const String storageKey = 'upcoming_reminders';

  @override
  Set<String> build() {
    return <String>{
      ...?ref.read(sharedPreferencesProvider).getStringList(storageKey),
    };
  }

  bool isReminded(AnimeRef animeRef) => state.contains(animeRef.opaque);

  Future<void> toggle(AnimeSummary anime) async {
    final String key = anime.ref.opaque;
    final Set<String> next = <String>{...state};
    if (!next.remove(key)) next.add(key);
    state = next;
    await _persist(next);
  }

  Future<void> remove(AnimeRef animeRef) async {
    if (!state.contains(animeRef.opaque)) return;
    final Set<String> next = <String>{...state}..remove(animeRef.opaque);
    state = next;
    await _persist(next);
  }

  Future<void> _persist(Set<String> values) async {
    try {
      await ref
          .read(sharedPreferencesProvider)
          .setStringList(storageKey, values.toList(growable: false));
    } on Object {
      // The reminder still holds for this session; the next write retries.
    }
  }
}

final upcomingRemindersProvider =
    NotifierProvider<UpcomingRemindersController, Set<String>>(
      UpcomingRemindersController.new,
    );
