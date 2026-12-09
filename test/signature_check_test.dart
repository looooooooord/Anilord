import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/signing/official_signature.dart';
import 'package:anilord/core/signing/unofficial_copy_screen.dart';
import 'package:anilord/core/utils/preferences.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  const String official =
      'A1:B2:C3:D4:E5:F6:07:18:29:3A:4B:5C:6D:7E:8F:90:'
      '01:12:23:34:45:56:67:78:89:9A:AB:BC:CD:DE:EF:F0';
  const String other =
      'F0:EF:DE:CD:BC:AB:9A:89:78:67:56:45:34:23:12:01:'
      '90:8F:7E:6D:5C:4B:3A:29:18:07:F6:E5:D4:C3:B2:A1';

  test('a fingerprint reduces to 64 lower-case hex characters', () {
    expect(
      OfficialSignature.normalize(official),
      'a1b2c3d4e5f60718293a4b5c6d7e8f900112233445566778899aabbccddeeff0',
    );
    expect(OfficialSignature.normalize('  a1 b2 '), 'a1b2');
    expect(OfficialSignature.normalize(''), '');
  });

  test('the official certificate matches its own digest', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    expect(digest, hasLength(32));
    expect(OfficialSignature.matchesDigest(official, digest), isTrue);
  });

  test('colons and letter case do not change the answer', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    final String bare = official.replaceAll(':', '').toLowerCase();
    expect(OfficialSignature.matchesDigest(bare, digest), isTrue);
    expect(OfficialSignature.matchesDigest('$bare ', digest), isTrue);
  });

  test('a copy signed with another key is refused', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    expect(OfficialSignature.matchesDigest(other, digest), isFalse);
  });

  test('a build with no official key trusts no one', () {
    expect(OfficialSignature.matchesDigest(official, const <int>[]), isFalse);
  });

  test('a malformed fingerprint never matches', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    expect(OfficialSignature.matchesDigest('', digest), isFalse);
    expect(OfficialSignature.matchesDigest('abcd', digest), isFalse);
    expect(OfficialSignature.matchesDigest('zz' * 32, digest), isFalse);
  });

  test('a digest of the wrong length never matches', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    expect(
      OfficialSignature.matchesDigest(official, digest.sublist(0, 16)),
      isFalse,
    );
  });

  test('the digest is not the fingerprint itself', () {
    final List<int> digest = OfficialSignature.digestOf(official);
    final String asHex = digest
        .map((int byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    expect(asHex, isNot(OfficialSignature.normalize(official)));
  });

  testWidgets('the block screen offers the official copy and exit', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: _app(const UnofficialCopyScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('هذه نسخة غير رسمية من التطبيق ولا يمكن المتابعة'),
      findsOneWidget,
    );
    expect(find.text('تنزيل النسخة الرسمية'), findsOneWidget);
    expect(find.text('خروج'), findsOneWidget);
  });

  testWidgets('the block screen ignores the back button', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: _app(const UnofficialCopyScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    await navigator.maybePop();
    await tester.pumpAndSettle();

    expect(find.byType(UnofficialCopyScreen), findsOneWidget);
  });
}
