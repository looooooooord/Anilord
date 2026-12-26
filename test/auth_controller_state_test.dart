import 'dart:async';
import 'dart:convert';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/session/firestore_cache.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/account_deletion.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.controller, {this.refreshResult});

  final StreamController<AppUser?> controller;
  AppUser? refreshResult;
  int refreshCalls = 0;
  final List<String> calls = <String>[];

  @override
  Stream<AppUser?> authStateChanges() {
    calls.add('stream-opened');
    return controller.stream;
  }

  @override
  Future<AppUser?> refreshProfile() async {
    refreshCalls++;
    calls.add('refresh');
    return refreshResult;
  }

  String? languageCode;

  @override
  void setLanguageCode(String languageCode) {
    this.languageCode = languageCode;
  }

  @override
  Future<void> clearLocalCaches() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    '${invocation.memberName} is not used in this test',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AUTH-04 profile unknown state', () {
    const AppUser unknownUser = AppUser(
      id: 'alice',
      displayName: '',
      email: 'alice@example.com',
      emailVerified: true,
      profileComplete: false,
      profileKnown: false,
    );
    const AppUser completeUser = AppUser(
      id: 'alice',
      displayName: 'Alice',
      email: 'alice@example.com',
      username: 'alice1',
      emailVerified: true,
      profileComplete: true,
    );

    test('state derivation and redirects never send unknown profile to completion', () {
      expect(accountStateOf(unknownUser), AccountState.profileUnknown);
      for (final String path in <String>[
        AppRoutes.signIn,
        AppRoutes.verifyEmail,
        AppRoutes.complete,
        AppRoutes.latest,
        AppRoutes.profile,
      ]) {
        expect(
          sessionRedirect(
            accountState: AccountState.profileUnknown,
            path: path,
            profileComplete: false,
          ),
          AppRoutes.profileUnknown,
          reason: path,
        );
      }
      expect(
        sessionRedirect(
          accountState: AccountState.profileUnknown,
          path: AppRoutes.profileUnknown,
          profileComplete: false,
        ),
        isNull,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.deletionPending,
          path: AppRoutes.complete,
          profileComplete: true,
        ),
        AppRoutes.deleting,
      );
      expect(
        sessionRedirect(
          accountState: AccountState.deletionPending,
          path: AppRoutes.deleting,
          profileComplete: true,
        ),
        isNull,
      );
      expect(
        accountStateOf(
          const AppUser(id: 'alice', displayName: 'A', deletionPending: true),
        ),
        AccountState.deletionPending,
      );
    });

    test('manual retry replaces the unknown profile with the fresh complete one', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final StreamController<AppUser?> stream = StreamController<AppUser?>();
      final _FakeAuthRepository repository = _FakeAuthRepository(
        stream,
        refreshResult: completeUser,
      );
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          authRepositoryProvider.overrideWithValue(repository),
          firestorePendingWipeProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(stream.close);

      stream.add(unknownUser);
      final AppUser? initial = await container.read(authControllerProvider.future);
      expect(initial?.profileKnown, isFalse);
      expect(accountStateOf(initial), AccountState.profileUnknown);

      await container.read(authControllerProvider.notifier).retryProfileLoad();
      final AppUser? fresh = container.read(authControllerProvider).asData?.value;
      expect(repository.refreshCalls, 1);
      expect(fresh?.profileKnown, isTrue);
      expect(accountStateOf(fresh), AccountState.complete);
    });
  });

  group('AUTH-03 deletion marker detection on startup', () {
    test('matching marker keeps the user in deletionPending', () async {
      final PendingDeletion pending = PendingDeletion(
        uid: 'alice',
        username: 'alice1',
        startedAt: DateTime.utc(2026, 12, 23),
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.pendingDeletion: jsonEncode(pending.toJson()),
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final StreamController<AppUser?> stream = StreamController<AppUser?>();
      final _FakeAuthRepository repository = _FakeAuthRepository(stream);
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          authRepositoryProvider.overrideWithValue(repository),
          firestorePendingWipeProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(stream.close);

      stream.add(const AppUser(id: 'alice', displayName: 'Alice'));
      final AppUser? user = await container.read(authControllerProvider.future);
      expect(user?.deletionPending, isTrue);
      expect(accountStateOf(user), AccountState.deletionPending);
      expect(preferences.containsKey(StorageKeys.pendingDeletion), isTrue);
    });

    test('marker of another uid is cleared', () async {
      final PendingDeletion pending = PendingDeletion(
        uid: 'old-user',
        username: 'old1',
        startedAt: DateTime.utc(2026, 12, 23),
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.pendingDeletion: jsonEncode(pending.toJson()),
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final StreamController<AppUser?> stream = StreamController<AppUser?>();
      final _FakeAuthRepository repository = _FakeAuthRepository(stream);
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          authRepositoryProvider.overrideWithValue(repository),
          firestorePendingWipeProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(stream.close);

      stream.add(const AppUser(id: 'alice', displayName: 'Alice'));
      final AppUser? user = await container.read(authControllerProvider.future);
      expect(user?.deletionPending, isFalse);
      expect(preferences.containsKey(StorageKeys.pendingDeletion), isFalse);
    });
  });

  group('SYNC-02 pending wipe ordering', () {
    test('pending wipe finishes before the auth stream is opened', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.firestorePendingWipe: true,
      });
      final SharedPreferences preferences = await SharedPreferences.getInstance();
      final StreamController<AppUser?> stream = StreamController<AppUser?>();
      final _FakeAuthRepository repository = _FakeAuthRepository(stream);
      final Completer<void> wipeGate = Completer<void>();
      final List<String> order = <String>[];
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          authRepositoryProvider.overrideWithValue(repository),
          firestorePendingWipeProvider.overrideWithValue(() async {
            order.add('wipe-start');
            await wipeGate.future;
            order.add('wipe-done');
          }),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(stream.close);

      final Future<AppUser?> future = container.read(authControllerProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect(order, <String>['wipe-start']);
      expect(repository.calls, isEmpty);

      wipeGate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(order, <String>['wipe-start', 'wipe-done']);
      expect(repository.calls, <String>['stream-opened']);
      expect(preferences.containsKey(StorageKeys.firestorePendingWipe), isFalse);

      stream.add(null);
      expect(await future, isNull);
    });
  });

  group('AUTH-06 transient failure type', () {
    test('transient failure is flagged and marked retryable', () {
      const AuthFailure failure = AuthTransientFailure();
      expect(failure.isTransient, isTrue);
      expect(const AuthUsernameTakenFailure().isTransient, isFalse);
      expect(const AuthPermissionDeniedFailure().isTransient, isFalse);
    });
  });
}
