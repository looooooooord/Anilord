import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/widgets/toast_ledger.dart';

void main() {
  test('the same message twice in two seconds is said once', () {
    final ToastLedger ledger = ToastLedger();
    final DateTime now = DateTime(2026, 12, 11, 18);

    expect(ledger.admit('info:تم الحفظ', now), isTrue);
    expect(
      ledger.admit('info:تم الحفظ', now.add(const Duration(milliseconds: 900))),
      isFalse,
    );
    expect(
      ledger.admit(
        'info:تم الحفظ',
        now.add(const Duration(milliseconds: 1999)),
      ),
      isFalse,
    );
    expect(
      ledger.admit('info:تم الحفظ', now.add(const Duration(seconds: 2))),
      isTrue,
    );
  });

  test('a different message is not held back by the first', () {
    final ToastLedger ledger = ToastLedger();
    final DateTime now = DateTime(2026, 12, 11, 18);

    expect(ledger.admit('error:فشل', now), isTrue);
    expect(
      ledger.admit('success:نجح', now.add(const Duration(milliseconds: 100))),
      isTrue,
    );
  });

  test('a state token moves forward even when its words are the same', () {
    final ToastLedger ledger = ToastLedger();
    final DateTime now = DateTime(2026, 12, 11, 18);

    expect(ledger.admit('success:token:download-1', now), isTrue);
    expect(
      ledger.admit(
        'success:token:download-1',
        now.add(const Duration(milliseconds: 500)),
      ),
      isFalse,
    );
    // Another token is another download, so it is not suppressed.
    expect(
      ledger.admit(
        'success:token:download-2',
        now.add(const Duration(milliseconds: 500)),
      ),
      isTrue,
    );
  });

  test('a forgotten message can be said again at once', () {
    final ToastLedger ledger = ToastLedger();
    final DateTime now = DateTime(2026, 12, 11, 18);
    ledger.admit('info:x', now);
    ledger.forget('info:x');
    expect(ledger.admit('info:x', now.add(const Duration(milliseconds: 50))), isTrue);
  });
}
