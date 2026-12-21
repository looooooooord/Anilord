import 'package:anilord/features/auth/domain/email_mask.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('maskEmail', () {
    test('keeps the first three characters and the domain', () {
      expect(maskEmail('someone@mail.com'), 'som************@mail.com');
    });

    test('keeps one character for a short local part', () {
      expect(maskEmail('ab@mail.com'), 'a************@mail.com');
    });

    test('leaves a value without an address as it is', () {
      expect(maskEmail('someone'), 'someone');
    });
  });
}
