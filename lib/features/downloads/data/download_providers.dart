import 'dart:io';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/features/downloads/data/download_background.dart';
import 'package:anilord/features/downloads/data/download_coordinator.dart';
import 'package:anilord/features/downloads/data/download_options_hub.dart';
import 'package:anilord/features/downloads/data/download_probe.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/data/download_store.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:disk_space_plus/disk_space_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';

const String _downloadsBoxName = 'downloads';
const String _downloadsFolder = 'media';

/// Opens the downloads box and prepares its folder. Called once while the
/// splash finishes; a storage failure leaves the rest of the app untouched.
Future<void> openDownloadStorage() async {
  try {
    if (!Hive.isBoxOpen(_downloadsBoxName)) {
      await Hive.openBox<dynamic>(_downloadsBoxName);
    }
    final Directory root = await downloadsRoot();
    if (!await root.exists()) await root.create(recursive: true);
  } on Object {
    // The downloads page reports its own empty state.
  }
}

/// The app-specific folder the episodes live in. [location] picks the app's
/// external files folder or its private support folder; no permission is
/// needed for either.
Future<Directory> downloadsRootFor(DownloadStorageLocation location) async {
  Directory? base;
  if (location == DownloadStorageLocation.external) {
    try {
      base = await getExternalStorageDirectory();
    } on Object {
      base = null;
    }
  }
  base ??= await getApplicationSupportDirectory();
  return Directory('${base.path}/$_downloadsFolder');
}

/// The default folder, kept for callers that do not read the preferences.
Future<Directory> downloadsRoot() =>
    downloadsRootFor(DownloadStorageLocation.external);

/// The store is created once the folder is known, keeping the folder lookup
/// off the synchronous provider path.
final downloadStoreFutureProvider = FutureProvider<DownloadStore>((ref) async {
  // The list of downloads has a single owner: this store. Keeping it alive keeps
  // one Hive watcher, one folder and one live list for the whole session.
  ref.keepAlive();
  // A scope change wipes the list, so the store is rebuilt for the new one.
  ref.watch(sessionScopeProvider);
  final DownloadPreferences prefs = ref.read(downloadPreferencesProvider);
  final Directory root = await downloadsRootFor(prefs.storageLocation);
  if (!await root.exists()) await root.create(recursive: true);
  if (!Hive.isBoxOpen(_downloadsBoxName)) {
    await Hive.openBox<dynamic>(_downloadsBoxName);
  }
  final DownloadStore store = DownloadStore(
    Hive.box<dynamic>(_downloadsBoxName),
    root,
  );
  ref.onDispose(store.dispose);
  return store;
});

final downloadServiceProvider = FutureProvider<DownloadService>((ref) async {
  ref.keepAlive();
  final DownloadStore store = await ref.watch(
    downloadStoreFutureProvider.future,
  );
  // The repository is followed, not watched: refreshing the sources must not
  // rebuild the downloader and drop running transfers on the floor.
  AnimeRepository repository = ref.read(animeRepositoryProvider);
  ref.listen<AnimeRepository>(animeRepositoryProvider, (
    AnimeRepository? previous,
    AnimeRepository next,
  ) {
    repository = next;
  });
  final DownloadBackground background = DownloadBackground();
  final HttpDownloadService service = HttpDownloadService(
    store: store,
    repository: () => repository,
    preferences: () => ref.read(downloadPreferencesProvider),
    localize: () => lookupAppLocalizations(ref.read(localeControllerProvider)),
    background: background,
    resolveStorageRoot: downloadsRootFor,
  );
  background.bindWake(() async {
    await service.restore();
  });
  await service.begin();
  ref.listen<DownloadPreferences>(downloadPreferencesProvider, (
    DownloadPreferences? previous,
    DownloadPreferences? next,
  ) {
    if (next == null) return;
    service.applyPreferences(next);
    if (previous != null &&
        previous.storageLocation != next.storageLocation) {
      service.applyStorageLocation(next.storageLocation);
    }
  });
  ref.onDispose(service.dispose);
  return service;
});

/// Reads what an episode will cost before it is queued.
final downloadProbeProvider = Provider<DownloadProbe>((ref) {
  final DownloadProbe probe = DownloadProbe(
    repository: ref.watch(animeRepositoryProvider),
  );
  ref.onDispose(probe.clear);
  return probe;
});

/// The per-episode options resource with cache, progressive updates and
/// request-id stale protection.
final downloadOptionsHubProvider = Provider<DownloadOptionsHub>((ref) {
  final DownloadOptionsHub hub = DownloadOptionsHub(
    repository: ref.watch(animeRepositoryProvider),
    probe: ref.watch(downloadProbeProvider),
  );
  ref.onDispose(hub.dispose);
  return hub;
});

/// The one coordinator every download gesture goes through.
final downloadCoordinatorProvider = Provider<DownloadCoordinator>((ref) {
  final AnimeRepository repository = ref.watch(animeRepositoryProvider);
  return DownloadCoordinator(
    loadEpisodes: (AnimeRef ref2) => repository.episodes(ref2),
    checkServers: (EpisodeRef episodeRef) =>
        repository.resolvedServers(episodeRef),
    service: () async => ref.read(downloadServiceProvider.future),
    preferences: () => ref.read(downloadPreferencesProvider),
  );
});

/// Every download, live.
///
/// It reads the store itself rather than the downloader, so a queued episode
/// shows on the page the instant it is written — and stays visible even while
/// the downloader is being rebuilt for a new source list.
final downloadItemsProvider = StreamProvider<List<DownloadItem>>((ref) async* {
  ref.keepAlive();
  final ContentGate gate = ref.watch(contentGateProvider);
  final DownloadStore store = await ref.watch(
    downloadStoreFutureProvider.future,
  );
  // Only the page is filtered: the downloads themselves keep running and the
  // files stay on disk for when the setting returns.
  yield* store.watch().map(
    (List<DownloadItem> items) =>
        List<DownloadItem>.unmodifiable(<DownloadItem>[
          for (final DownloadItem item in items)
            if (!gate.hidesSummary(item.anime)) item,
        ]),
  );
});

/// Downloads that are queued or running, for the small badges.
final activeDownloadCountProvider = Provider<int>((ref) {
  final List<DownloadItem> items =
      ref.watch(downloadItemsProvider).asData?.value ?? const <DownloadItem>[];
  return items.where((DownloadItem item) => item.status.isActive).length;
});

/// The bytes the downloads occupy, refreshed whenever the list changes.
final downloadBytesProvider = FutureProvider<int>((ref) async {
  ref.watch(downloadItemsProvider);
  final DownloadService service = await ref.watch(
    downloadServiceProvider.future,
  );
  return service.usedBytes();
});

/// The free space left on the device, in bytes.
final downloadsFreeSpaceProvider = FutureProvider<int>((ref) async {
  try {
    final double? free = await DiskSpacePlus().getFreeDiskSpace;
    return ((free ?? 0) * 1024 * 1024).round();
  } on Object {
    return 0;
  }
});

/// The completed download of one episode, read before streaming.
final downloadedEpisodeProvider =
    FutureProvider.family<DownloadItem?, EpisodeRef>((ref, episode) async {
      final DownloadService service = await ref.watch(
        downloadServiceProvider.future,
      );
      return service.completedFor(episode);
    });
