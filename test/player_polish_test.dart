import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/session/account_data_purge.dart';
import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/features/player/data/device_status.dart';
import 'package:anilord/features/player/domain/player_clock.dart';
import 'package:anilord/features/player/domain/player_memory.dart';
import 'package:anilord/features/player/presentation/widgets/player_status_clock.dart';

const AnimeRef _ref = AnimeRef(sourceId: 'src', key: 'one-piece');

Widget _app(Widget child) => ProviderScope(
  child: MaterialApp(
    locale: const Locale('ar'),
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  group('end time', () {
    final DateTime now = DateTime(2026, 12, 7, 22, 31);

    test('it is now plus the remaining time', () {
      expect(
        playerEndTime(
          now: now,
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 34),
          speed: 1,
          playing: true,
        ),
        now.add(const Duration(minutes: 24)),
      );
    });

    test('the speed divides the remaining time', () {
      expect(
        playerEndTime(
          now: now,
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 34),
          speed: 1.5,
          playing: true,
        ),
        now.add(const Duration(minutes: 16)),
      );
      expect(
        playerEndTime(
          now: now,
          position: const Duration(minutes: 10),
          duration: const Duration(minutes: 34),
          speed: 2,
          playing: true,
        ),
        now.add(const Duration(minutes: 12)),
      );
    });

    test('a seek moves it, and an unknown duration hides it', () {
      expect(
        playerEndTime(
          now: now,
          position: const Duration(minutes: 30),
          duration: const Duration(minutes: 34),
          speed: 1,
          playing: true,
        ),
        now.add(const Duration(minutes: 4)),
      );
      expect(
        playerEndTime(
          now: now,
          position: Duration.zero,
          duration: Duration.zero,
          speed: 1,
          playing: true,
        ),
        isNull,
      );
    });

    test('the clock wakes on the next whole minute', () {
      expect(
        nextMinute(DateTime(2026, 12, 7, 22, 31, 42)),
        DateTime(2026, 12, 7, 22, 32),
      );
      expect(
        nextMinute(DateTime(2026, 12, 7, 23, 59, 30)),
        DateTime(2026, 12, 8),
      );
    });
  });

  group('per-anime memory', () {
    late SharedPreferences preferences;
    const SessionScope first = SessionScope(
      id: 'user:first',
      userId: 'first',
      isGuest: false,
    );
    const SessionScope second = SessionScope(
      id: 'user:second',
      userId: 'second',
      isGuest: false,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      preferences = await SharedPreferences.getInstance();
    });

    test('the frame, the speed and the subtitle survive a round trip', () {
      final PlayerMemoryRepository repo = PlayerMemoryRepository(
        preferences,
        first,
      );
      expect(repo.read(_ref).isEmpty, isTrue);

      final PlayerMemory memory = const PlayerMemory()
          .withFit(BoxFit.cover)
          .withSpeed(1.5)
          .withSubtitle('العربية');
      repo.write(_ref, memory);

      final PlayerMemory read = repo.read(_ref);
      expect(read.fit, BoxFit.cover);
      expect(read.speed, 1.5);
      expect(read.subtitleLanguage, 'العربية');
      expect(read.subtitleOff, isFalse);
      expect(PlayerMemory.fromJson(read.toJson()).speed, 1.5);
    });

    test('turning subtitles off is remembered as a choice', () {
      final PlayerMemoryRepository repo = PlayerMemoryRepository(
        preferences,
        first,
      );
      repo.write(_ref, const PlayerMemory().withSubtitle('English'));
      repo.write(_ref, repo.read(_ref).withSubtitle(null));
      final PlayerMemory read = repo.read(_ref);
      expect(read.subtitleLanguage, isNull);
      expect(read.subtitleOff, isTrue);
      expect(read.hasSubtitleChoice, isTrue);
    });

    test('two accounts never see each other memory', () {
      final PlayerMemoryRepository mine = PlayerMemoryRepository(
        preferences,
        first,
      );
      final PlayerMemoryRepository theirs = PlayerMemoryRepository(
        preferences,
        second,
      );
      mine.write(_ref, const PlayerMemory().withSpeed(2));
      expect(mine.read(_ref).speed, 2);
      expect(theirs.read(_ref).isEmpty, isTrue);

      theirs.write(_ref, const PlayerMemory().withSpeed(0.5));
      expect(mine.read(_ref).speed, 2);
    });

    test('a sign-out wipes it', () async {
      final PlayerMemoryRepository repo = PlayerMemoryRepository(
        preferences,
        first,
      );
      repo.write(_ref, const PlayerMemory().withSpeed(2));
      expect(repo.read(_ref).speed, 2);

      await AccountDataPurge.wipePreferences(preferences);
      expect(repo.read(_ref).isEmpty, isTrue);
    });
  });

  group('rotation lock', () {
    test('each landscape rotation maps to its own side', () {
      expect(
        DeviceStatus.landscapeOf(1),
        DeviceOrientation.landscapeLeft,
      );
      expect(
        DeviceStatus.landscapeOf(3),
        DeviceOrientation.landscapeRight,
      );
    });
  });

  group('player status clock', () {
    testWidgets('it shows the battery and the time while active', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          PlayerStatusClock(
            nowProvider: () => DateTime(2026, 12, 7, 22, 42),
            batteryProvider: () async =>
                const DeviceBattery(level: 87, charging: false),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('87%'), findsOneWidget);
      expect(find.byIcon(PhosphorIconsRegular.batteryHigh), findsOneWidget);
      expect(find.textContaining('42'), findsOneWidget);

      // The timers belong to the widget: leaving the tree stops them.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
    });

    testWidgets('charging swaps the icon, and hidden controls stop reading', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _app(
          PlayerStatusClock(
            nowProvider: () => DateTime(2026, 12, 7, 22, 42),
            batteryProvider: () async =>
                const DeviceBattery(level: 12, charging: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(PhosphorIconsRegular.batteryCharging), findsOneWidget);

      await tester.pumpWidget(
        _app(
          PlayerStatusClock(
            active: false,
            nowProvider: () => DateTime(2026, 12, 7, 22, 42),
            batteryProvider: () async =>
                const DeviceBattery(level: 12, charging: true),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('12%'), findsNothing);
      expect(find.textContaining('42'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
    });
  });
}
