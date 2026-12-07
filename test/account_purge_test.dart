import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:anilord/core/session/account_data_purge.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/features/library/data/hive_library_repository.dart';
import 'package:anilord/features/library/domain/library_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('anilord-purge');
    Hive.init(directory.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await directory.delete(recursive: true);
    } on Object {
      // A temporary directory that is already gone needs no work.
    }
  });

  test('a wiped box stays usable by the repository that reads it', () async {
    await Hive.openBox<dynamic>('library_entries');
    final HiveLibraryRepository repository = HiveLibraryRepository(
      Hive.box<dynamic>('library_entries'),
    );
    addTearDown(repository.dispose);
    final AnimeSummary anime = const AnimeSummary(
      ref: AnimeRef(sourceId: 's', key: 'a'),
      title: 'أنمي',
      coverUrl: '',
    );
    await repository.add(anime, LibrarySection.watching);
    expect(repository.entry(anime.ref), isNotNull);

    await AccountDataPurge.wipeBoxes();

    // The handle the repository was given is still valid, and the entry is
    // gone: deleting the box itself threw here instead.
    expect(repository.entry(anime.ref), isNull);
    expect(Hive.box<dynamic>('library_entries').isEmpty, isTrue);
  });
}
