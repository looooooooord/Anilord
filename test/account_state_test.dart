import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('accountStateOf', () {
    test('no session is signed out', () {
      expect(accountStateOf(null), AccountState.signedOut);
    });
  });

  group('isAuthPath', () {
    test('recognises the authentication screens', () {
      for (final String path in <String>[
        '/auth/sign-in',
        '/auth/register',
        '/auth/verify-email',
        '/auth/forgot-password',
        '/auth/complete-profile',
      ]) {
        expect(isAuthPath(path), isTrue, reason: path);
      }
    });

    test('leaves the main screens alone', () {
      for (final String path in <String>['/home', '/library', '/profile']) {
        expect(isAuthPath(path), isFalse, reason: path);
      }
    });
  });
}
