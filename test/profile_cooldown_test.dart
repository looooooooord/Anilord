import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/profile/presentation/widgets/cooldown_countdown.dart';

void main() {
  group('cooldown windows', () {
    final DateTime changed = DateTime(2026, 1, 1, 12);

    test('the username waits exactly seven days', () {
      expect(usernameChangeAllowedAt(null, now: changed), isNull);
      expect(
        usernameChangeAllowedAt(
          changed,
          now: changed.add(const Duration(days: 6, hours: 23)),
        ),
        isNotNull,
      );
      expect(
        usernameChangeAllowedAt(
          changed,
          now: changed.add(const Duration(days: 7)),
        ),
        isNull,
      );
    });

    test('the display name waits exactly twenty-four hours', () {
      expect(displayNameChangeAllowedAt(null, now: changed), isNull);
      expect(
        displayNameChangeAllowedAt(
          changed,
          now: changed.add(const Duration(hours: 23, minutes: 59)),
        ),
        isNotNull,
      );
      expect(
        displayNameChangeAllowedAt(
          changed,
          now: changed.add(const Duration(hours: 24)),
        ),
        isNull,
      );
    });

    test('the display-name stamp survives a profile round trip', () {
      final AppUser user = AppUser(
        id: 'u1',
        displayName: 'Name',
        displayNameChangedAt: changed,
      );
      final AppUser restored = AppUser.fromJson(user.toJson());
      expect(restored.displayNameChangedAt, changed);
      expect(restored, user);
    });
  });

  testWidgets('the countdown ticks to zero and unlocks once', (
    WidgetTester tester,
  ) async {
    DateTime now = DateTime(2026, 1, 1, 12);
    int unlocks = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: CooldownCountdown(
              until: now.add(const Duration(seconds: 2)),
              clock: () => now,
              onUnlocked: () => unlocks++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('يمكنك التغيير الآن'), findsNothing);
    expect(find.text('ثانية'), findsOneWidget);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('يمكنك التغيير الآن'), findsNothing);

    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('يمكنك التغيير الآن'), findsOneWidget);
    expect(unlocks, 1);

    // Another tick must not call the unlock again.
    await tester.pump(const Duration(seconds: 1));
    expect(unlocks, 1);
  });
}
