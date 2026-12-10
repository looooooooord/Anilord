import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/session/session_providers.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/library_section.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

const AppUser _account = AppUser(id: 'u9', displayName: 'Nine');
const AnimeRef _ref = AnimeRef(sourceId: 'test', key: 'fresh');

class _ScopeController extends Notifier<SessionScope> {
  @override
  SessionScope build() => SessionScope.none;

  void setScope(SessionScope scope) => state = scope;
}

final _scopeProvider = NotifierProvider<_ScopeController, SessionScope>(
  _ScopeController.new,
);

/// A local change made after sign-in must reach a service that writes through
/// the current stores. The stores are rebuilt for every session scope, so a
/// service built before that change was reading a store that no longer reports
/// changes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sync_scope_rebind_test');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await dir.delete(recursive: true);
    } on Object {
      // The temporary folder may already be gone.
    }
  });

  test('a scope change rebinds the sync service to the current stores',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final FakeFirebaseFirestore firestore = FakeFirebaseFirestore();
    for (final String name in <String>[
      'library_entries',
      'watch_progress',
      'watch_stats',
    ]) {
      await Hive.openBox<dynamic>(name);
    }

    final ProviderContainer container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        sessionScopeProvider.overrideWith(
          (Ref ref) => ref.watch(_scopeProvider),
        ),
        firestoreProvider.overrideWithValue(firestore),
      ],
    );
    addTearDown(container.dispose);

    // A start with no session builds the service once, for the empty scope.
    final SyncService before = container.read(syncServiceProvider);
    expect(identical(container.read(syncServiceProvider), before), isTrue);

    container
        .read(_scopeProvider.notifier)
        .setScope(SessionScope.forUser(_account));

    final SyncService after = container.read(syncServiceProvider);
    expect(
      identical(after, before),
      isFalse,
      reason: 'the signed-in service must not keep the guest stores',
    );

    await after.attach(_account.id, enabled: true);

    // The change goes through the store the screen writes to.
    await container
        .read(libraryRepositoryProvider)
        .add(
          AnimeSummary(
            ref: _ref,
            title: 'Fresh',
            coverUrl: '',
          ),
          LibrarySection.later,
        );

    final DateTime deadline = DateTime.now().add(const Duration(seconds: 8));
    while (true) {
      final QuerySnapshot<Map<String, dynamic>> snap = await firestore
          .collection('users/${_account.id}/library')
          .get();
      if (snap.docs.isNotEmpty) {
        expect(snap.docs.first.id, _ref.opaque);
        expect(snap.docs.first.data()['section'], 'later');
        expect(snap.docs.first.data()['deleted'], isFalse);
        break;
      }
      if (DateTime.now().isAfter(deadline)) {
        fail('the library change never reached the server');
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  });
}
