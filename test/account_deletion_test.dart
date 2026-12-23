import 'dart:convert';

import 'package:anilord/features/auth/domain/account_deletion.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements PendingDeletionStore {
  PendingDeletion? value;
  int writes = 0;
  int clears = 0;

  @override
  Future<PendingDeletion?> read() async => value;

  @override
  Future<void> write(PendingDeletion pending) async {
    writes++;
    value = pending;
  }

  @override
  Future<void> clear() async {
    clears++;
    value = null;
  }
}

class _RecordingBackend implements AccountDeletionBackend {
  final List<String> calls = <String>[];
  bool failRemoteMark = false;
  bool failCloud = false;
  bool failAuth = false;

  @override
  Future<void> markRemote(PendingDeletion pending) async {
    calls.add('remote');
    if (failRemoteMark) throw StateError('remote failed');
  }

  @override
  Future<void> deleteCloudData(PendingDeletion pending) async {
    calls.add('cloud:${pending.username}');
    if (failCloud) throw StateError('cloud failed');
  }

  @override
  Future<void> deleteAuthUser() async {
    calls.add('auth');
    if (failAuth) throw StateError('auth failed');
  }
}

void main() {
  group('AUTH-03 deletion state machine', () {
    late _MemoryStore store;
    late _RecordingBackend backend;
    late AccountDeletionRunner runner;

    setUp(() {
      store = _MemoryStore();
      backend = _RecordingBackend();
      runner = AccountDeletionRunner(store: store, backend: backend);
    });

    test('writes the marker before any destructive step', () async {
      final PendingDeletion pending = await runner.begin(
        uid: 'alice',
        username: 'alice1',
        now: DateTime.utc(2026, 12, 23),
      );
      expect(store.value, pending);
      expect(store.writes, 1);
      expect(backend.calls, <String>['remote']);

      await runner.deleteCloudAndAuth(pending);
      expect(backend.calls, <String>['remote', 'cloud:alice1', 'auth']);
      await runner.finish();
      expect(store.value, isNull);
      expect(store.clears, 1);
    });

    test('a failed cloud step keeps the marker for a retry', () async {
      final PendingDeletion pending = await runner.begin(
        uid: 'alice',
        username: 'alice1',
      );
      backend.failCloud = true;
      await expectLater(
        runner.deleteCloudAndAuth(pending),
        throwsA(isA<StateError>()),
      );
      expect(store.value, isNotNull);
      expect(backend.calls, <String>['remote', 'cloud:alice1']);

      backend.failCloud = false;
      await runner.resume();
      expect(backend.calls, <String>[
        'remote',
        'cloud:alice1',
        'cloud:alice1',
        'auth',
      ]);
      await runner.finish();
      expect(store.value, isNull);
    });

    test('a failed Auth step keeps the marker and retry deletes cloud data again safely', () async {
      final PendingDeletion pending = await runner.begin(
        uid: 'alice',
        username: 'alice1',
      );
      backend.failAuth = true;
      await expectLater(
        runner.deleteCloudAndAuth(pending),
        throwsA(isA<StateError>()),
      );
      expect(store.value?.uid, 'alice');
      expect(backend.calls, <String>['remote', 'cloud:alice1', 'auth']);

      backend.failAuth = false;
      await runner.resume();
      expect(backend.calls, <String>[
        'remote',
        'cloud:alice1',
        'auth',
        'cloud:alice1',
        'auth',
      ]);
      await runner.finish();
      expect(store.value, isNull);
    });

    test('a restart mid-way resumes from the stored marker', () async {
      await runner.begin(uid: 'alice', username: 'alice1');
      // A new runner simulates the app process after a restart.
      final AccountDeletionRunner restarted = AccountDeletionRunner(
        store: store,
        backend: backend,
      );
      final PendingDeletion? pending = await restarted.pending();
      expect(pending?.uid, 'alice');
      expect(pending?.username, 'alice1');
      await restarted.resume();
      expect(backend.calls, <String>['remote', 'cloud:alice1', 'auth']);
      await restarted.finish();
      expect(await restarted.pending(), isNull);
    });

    test('a failed remote marker is ignored and the local marker remains', () async {
      backend.failRemoteMark = true;
      final PendingDeletion pending = await runner.begin(
        uid: 'alice',
        username: 'alice1',
      );
      expect(store.value, pending);
      expect(backend.calls, <String>['remote']);
    });

    test('resume without a marker is a no-op', () async {
      expect(await runner.resume(), isNull);
      expect(backend.calls, isEmpty);
    });
  });

  group('PendingDeletion serialization', () {
    test('round trips and rejects broken values', () {
      final PendingDeletion pending = PendingDeletion(
        uid: 'alice',
        username: 'alice1',
        startedAt: DateTime.utc(2026, 12, 23, 10, 30),
      );
      final PendingDeletion? decoded = PendingDeletion.fromJson(
        jsonEncode(pending.toJson()),
      );
      expect(decoded, pending);
      expect(PendingDeletion.fromJson('not-json'), isNull);
      expect(PendingDeletion.fromJson('{"uid":""}'), isNull);
      expect(PendingDeletion.fromJson(null), isNull);
    });
  });
}
