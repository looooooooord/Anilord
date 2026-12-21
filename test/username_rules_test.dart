import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeUsername', () {
    test('trims and lowercases', () {
      expect(normalizeUsername('  FooBar  '), 'foobar');
    });
  });

  group('isValidUsernameFormat', () {
    test('valid simple', () {
      expect(isValidUsernameFormat('abc'), isTrue);
      expect(isValidUsernameFormat('user_1'), isTrue);
      expect(isValidUsernameFormat('a.b.c'), isTrue);
    });
    test('too short / too long', () {
      expect(isValidUsernameFormat('ab'), isFalse);
      expect(isValidUsernameFormat('a' * 21), isFalse);
    });
    test('must start with letter', () {
      expect(isValidUsernameFormat('1abc'), isFalse);
      expect(isValidUsernameFormat('_abc'), isFalse);
      expect(isValidUsernameFormat('.abc'), isFalse);
    });
    test('invalid chars', () {
      expect(isValidUsernameFormat('ab-c'), isFalse);
      expect(isValidUsernameFormat('ab c'), isFalse);
      expect(
        isValidUsernameFormat('Abc'),
        isFalse,
      ); // uppercase not allowed in normalized
    });
  });

  group('reserved', () {
    test('reserved names blocked', () {
      expect(isReservedUsername('admin'), isTrue);
      expect(isReservedUsername('ADMIN'), isTrue);
      expect(isValidUsername('admin'), isFalse);
    });
    test('normal name ok', () {
      expect(isValidUsername('hello123'), isTrue);
    });
  });

  group('usernameInvalidReason', () {
    test('empty', () => expect(usernameInvalidReason(''), 'empty'));
    test('too short', () => expect(usernameInvalidReason('ab'), 'tooShort'));
    test('too long', () => expect(usernameInvalidReason('a' * 21), 'tooLong'));
    test(
      'must start with letter',
      () => expect(usernameInvalidReason('1abc'), 'mustStartWithLetter'),
    );
    test(
      'invalid chars',
      () => expect(usernameInvalidReason('ab-c'), 'invalidChars'),
    );
    test('reserved', () => expect(usernameInvalidReason('admin'), 'reserved'));
    test(
      'valid -> null',
      () => expect(usernameInvalidReason('valid_name'), isNull),
    );
  });

  group('suggestUsernames', () {
    test('returns 3-6 candidates, all valid & unique', () {
      final List<String> s = suggestUsernames('takenname', 'Display Name');
      expect(s.length, greaterThanOrEqualTo(3));
      expect(s.length, lessThanOrEqualTo(6));
      for (final String c in s) {
        expect(isValidUsername(c), isTrue);
      }
      expect(s.toSet().length, s.length);
    });
    test('empty input falls back to display name', () {
      final List<String> s = suggestUsernames('', 'Ahmad');
      expect(s, isNotEmpty);
      expect(s.every(isValidUsername), isTrue);
    });
  });

  group('formatUsernameInput', () {
    test('uppercases converted', () {
      expect(formatUsernameInput('ABC'), 'abc');
    });
    test('drops disallowed chars', () {
      expect(formatUsernameInput('a b-c'), 'abc');
    });
    test('truncates to 20', () {
      expect(formatUsernameInput('a' * 30), 'a' * 20);
    });
  });
}
