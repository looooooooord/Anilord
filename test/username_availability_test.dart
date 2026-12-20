import 'dart:async';

import 'package:anilord/features/auth/presentation/username_checker.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('suggestUsernames', () {
    test('produces deterministic, valid, unique candidates', () {
      final DateTime fixed = DateTime.utc(2026, 1, 1);
      final List<String> first = suggestUsernames(
        'takenname',
        'Display Name',
        now: fixed,
      );
      final List<String> second = suggestUsernames(
        'takenname',
        'Display Name',
        now: fixed,
      );
      expect(first, second);
      expect(first.length, greaterThanOrEqualTo(3));
      expect(first.length, lessThanOrEqualTo(6));
      expect(first.toSet().length, first.length);
      for (final String candidate in first) {
        expect(isValidUsername(candidate), isTrue, reason: candidate);
        expect(candidate, isNot('takenname'));
      }
      expect(first, contains('takenname_26'));
      expect(first, contains('takenname.26'));
    });

    test('always starts with a letter and respects the 20 char limit', () {
      final List<String> fromDigits = suggestUsernames(
        '12345',
        '',
        now: DateTime.utc(2026),
      );
      expect(fromDigits, isNotEmpty);
      for (final String candidate in fromDigits) {
        expect(candidate.length, lessThanOrEqualTo(20));
        expect(RegExp(r'^[a-z]').hasMatch(candidate), isTrue);
        expect(isValidUsername(candidate), isTrue);
      }
      final List<String> fromLong = suggestUsernames(
        'averyveryverylongusername',
        '',
        now: DateTime.utc(2026),
      );
      expect(fromLong, isNotEmpty);
      expect(fromLong.every((String c) => c.length <= 20), isTrue);
      expect(fromLong.every(isValidUsername), isTrue);
    });
  });

  group('UsernameAvailabilityMachine', () {
    test('empty input stays empty and never calls the server', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin('', ownUsername: 'ali');
      expect(state.status, UsernameStatus.empty);
      expect(state.isAvailable, isFalse);
    });

    test('invalid input reports a specific reason', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      expect(machine.begin('ab').status, UsernameStatus.invalid);
      expect(machine.begin('ab').reason, 'tooShort');
      expect(machine.begin('1abc').reason, 'mustStartWithLetter');
      expect(machine.begin('ab-c').reason, 'invalidChars');
      expect(machine.begin('admin').reason, 'reserved');
      expect(machine.begin('valid_name').status, UsernameStatus.checking);
    });

    test('own current username is available, never taken', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin(
        'Alice',
        ownUsername: 'alice',
      );
      expect(state.status, UsernameStatus.available);
      expect(state.isOwn, isTrue);
      expect(state.needsLookup, isFalse);
    });

    test('resolve accepts only the current request and input', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability first = machine.begin('alice');
      expect(first.status, UsernameStatus.checking);
      final UsernameAvailability second = machine.begin('bob');
      expect(second.status, UsernameStatus.checking);
      expect(second.requestId, isNot(first.requestId));

      // A late answer for the old input is ignored.
      expect(machine.resolve(first.requestId, available: false), isFalse);
      expect(machine.state.username, 'bob');
      expect(machine.state.status, UsernameStatus.checking);

      expect(machine.resolve(second.requestId, available: true), isTrue);
      expect(machine.state.status, UsernameStatus.available);
      expect(machine.state.isAvailable, isTrue);
    });

    test('taken stores verified suggestions only for the same input', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin('alice');
      expect(machine.resolve(state.requestId, available: false), isTrue);
      expect(machine.state.status, UsernameStatus.taken);
      expect(
        machine.setSuggestions('alice', <String>[
          'alice_26',
        ], requestId: state.requestId),
        isTrue,
      );
      expect(machine.state.suggestions, <String>['alice_26']);
      expect(machine.setSuggestions('bob', <String>['bob_26']), isFalse);
    });

    test('a failed lookup is unknown, never available', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin('alice');
      expect(machine.fail(state.requestId), isTrue);
      expect(machine.state.status, UsernameStatus.unknown);
      expect(machine.state.isAvailable, isFalse);
      expect(machine.resolve(state.requestId, available: true), isFalse);
    });

    test('a lost reservation race marks the current handle taken', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin('alice');
      expect(machine.resolve(state.requestId, available: true), isTrue);
      final UsernameAvailability taken = machine.markTaken();
      expect(taken.status, UsernameStatus.taken);
      expect(taken.username, 'alice');
      expect(taken.isAvailable, isFalse);
      // A late answer for the old request cannot make it available again.
      expect(machine.resolve(state.requestId, available: true), isFalse);
    });

    test('cancel drops the in-flight request', () {
      final UsernameAvailabilityMachine machine = UsernameAvailabilityMachine();
      final UsernameAvailability state = machine.begin('alice');
      machine.cancel();
      expect(machine.state.status, UsernameStatus.empty);
      expect(machine.resolve(state.requestId, available: true), isFalse);
    });
  });

  group('verifiedUsernameSuggestions', () {
    test(
      'returns up to three available names and skips taken/errors',
      () async {
        final Set<String> taken = <String>{'alice_26', 'alice.26'};
        var calls = 0;
        final List<String> result = await verifiedUsernameSuggestions(
          candidates: <String>[
            'alice_26',
            'alice.26',
            'alice2026',
            'the_alice',
            'alice_261',
          ],
          isCurrent: () => true,
          check: (String name) async {
            calls++;
            if (name == 'the_alice') throw StateError('network');
            return !taken.contains(name);
          },
          limit: 3,
        );
        expect(result, <String>['alice2026', 'alice_261']);
        expect(calls, 5);
      },
    );

    test(
      'drops a suggestion when the input changes during the check',
      () async {
        int calls = 0;
        bool active = true;
        final Completer<bool> gate = Completer<bool>();
        final Future<List<String>> pending = verifiedUsernameSuggestions(
          candidates: <String>['alice_26', 'alice.26', 'alice2026'],
          isCurrent: () => active,
          check: (String name) {
            calls++;
            return gate.future;
          },
          limit: 3,
        );
        active = false;
        gate.complete(true);
        final List<String> result = await pending;
        expect(result, isEmpty);
        expect(calls, 1);
      },
    );
  });
}
