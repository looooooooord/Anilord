import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/features/library/data/hive_library_list_repository.dart';
import 'package:anilord/features/library/data/hive_library_repository.dart';
import 'package:anilord/features/library/data/hive_watch_progress_repository.dart';
import 'package:anilord/features/library/domain/library_entry.dart';
import 'package:anilord/features/library/domain/library_list.dart';
import 'package:anilord/features/library/domain/library_repository.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

const String _libraryBoxName = 'library_entries';
const String _progressBoxName = 'watch_progress';
const String _libraryListsBoxName = 'library_lists';

/// Opens only the two boxes the first screen needs: the library entries and
/// the continue-watching progress. The lists box opens after the first frame.
Future<void> openMinimumLibraryStorage() async {
  try {
    if (!Hive.isBoxOpen(_libraryBoxName)) {
      await Hive.openBox<dynamic>(_libraryBoxName);
    }
    if (!Hive.isBoxOpen(_progressBoxName)) {
      await Hive.openBox<dynamic>(_progressBoxName);
    }
  } on Object {
    // The library reports the failure through its own states.
  }
}

/// Opens the library lists box; deferred until after the first frame.
Future<void> openLibraryListsStorage() async {
  try {
    if (!Hive.isBoxOpen(_libraryListsBoxName)) {
      await Hive.openBox<dynamic>(_libraryListsBoxName);
    }
  } on Object {
    // The lists page reports its own empty state.
  }
}

/// Opens all library boxes; kept for callers that need the full library.
Future<void> openLibraryStorage() async {
  await openMinimumLibraryStorage();
  await openLibraryListsStorage();
}

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  // The device holds one account's data at a time: a scope change wipes it and
  // rebuilds every repository from the new scope.
  ref.watch(sessionScopeProvider);
  final HiveLibraryRepository repository = HiveLibraryRepository(
    Hive.box<dynamic>(_libraryBoxName),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// The library as this account may see it: a hidden work stays in storage and
/// returns the moment the +18 setting is enabled again.
final libraryEntriesProvider = StreamProvider<List<LibraryEntry>>((ref) {
  final ContentGate gate = ref.watch(contentGateProvider);
  return ref
      .watch(libraryRepositoryProvider)
      .watchAll()
      .map(
        (List<LibraryEntry> entries) =>
            List<LibraryEntry>.unmodifiable(<LibraryEntry>[
              for (final LibraryEntry entry in entries)
                if (!gate.hidesSummary(entry.snapshot)) entry,
            ]),
      );
});

final watchProgressRepositoryProvider = Provider<WatchProgressRepository>((
  ref,
) {
  ref.watch(sessionScopeProvider);
  final HiveWatchProgressRepository repository = HiveWatchProgressRepository(
    Hive.box<dynamic>(_progressBoxName),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final watchProgressProvider = StreamProvider<List<WatchProgress>>((ref) {
  return ref.watch(watchProgressRepositoryProvider).watchAll();
});

final libraryListRepositoryProvider = Provider<HiveLibraryListRepository>((ref) {
  ref.watch(sessionScopeProvider);
  final HiveLibraryListRepository repository = HiveLibraryListRepository(
    Hive.box<dynamic>(_libraryListsBoxName),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

final libraryListsProvider = StreamProvider<List<LibraryList>>((ref) {
  ref.watch(contentGateProvider);
  return ref.watch(libraryListRepositoryProvider).watchAll();
});
