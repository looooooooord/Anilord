import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/theme/app_density.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/pressable_scale.dart';
import 'package:anilord/core/widgets/snapshot_transition.dart';

LatestEpisode _episode() {
  return LatestEpisode(
    animeRef: const AnimeRef(sourceId: 'test', key: 'one-piece'),
    animeTitle: 'ون بيس',
    episodeRef: const EpisodeRef(
      sourceId: 'test',
      animeKey: 'one-piece',
      key: 'ep-1',
    ),
    episodeNumber: 1,
    coverUrl: '',
    rating: 8.4,
    releasedAt: DateTime.now(),
  );
}

Widget _app({required Widget home, ThemeData? theme}) {
  return ProviderScope(
    overrides: [dataSaverActiveProvider.overrideWithValue(false)],
    child: MaterialApp(
      theme: theme ?? AppTheme.dark,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: home,
    ),
  );
}

void main() {
  test('every appearance paints its own solid text colours', () {
    // The palette states the primary and secondary text colours per
    // appearance; no appearance fades its body text with an alpha, so the
    // contrast is exactly the token's own.
    for (final ThemeData theme in <ThemeData>[
      AppTheme.light,
      AppTheme.dark,
      AppTheme.black,
    ]) {
      final AppPalette palette = theme.extension<AppPalette>()!;
      expect(theme.textTheme.bodyLarge!.color, palette.textPrimary);
      expect(theme.textTheme.titleMedium!.color, palette.textPrimary);
      expect(theme.textTheme.bodyMedium!.color, palette.textSecondary);
      expect(theme.textTheme.bodySmall!.color, palette.textSecondary);
      expect(theme.scaffoldBackgroundColor, palette.background);
      expect(theme.colorScheme.surface, palette.surface);
    }
    expect(AppTheme.dark.disabledColor.a, closeTo(0.38, 0.02));
  });

  test('density tokens keep the comfortable row as it was and tighten it', () {
    expect(DensityTokens.comfortable.coverWidth, 92);
    expect(DensityTokens.compact.coverWidth, 80);
    expect(
      DensityTokens.compact.rowVerticalPadding,
      lessThan(DensityTokens.comfortable.rowVerticalPadding),
    );
    expect(
      DensityTokens.compact.notificationRowPadding,
      lessThan(DensityTokens.comfortable.notificationRowPadding),
    );
    expect(DensityTokens.of(ListDensity.compact), DensityTokens.compact);
    expect(DensityTokens.of(ListDensity.comfortable), DensityTokens.comfortable);
  });

  testWidgets('the list card follows the density and keeps one card', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        dataSaverActiveProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    Widget card() => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Center(child: AnimeListCard.episode(episode: _episode())),
        ),
      ),
    );

    await tester.pumpWidget(card());
    await tester.pumpAndSettle();
    final double comfortable = tester
        .getSize(find.byType(AppNetworkImage))
        .height;

    await container.read(appSettingsProvider.notifier).setDensity(
      ListDensity.compact,
    );
    await tester.pumpAndSettle();
    final double compact = tester
        .getSize(find.byType(AppNetworkImage))
        .height;

    expect(find.byType(AnimeListCard), findsOneWidget);
    expect(comfortable, 138);
    expect(compact, 120);
  });

  testWidgets('press scales to 0.98 and releases back to 1', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        home: const Scaffold(
          body: Center(
            child: PressableScale(child: SizedBox(width: 120, height: 120)),
          ),
        ),
      ),
    );
    expect(find.byType(FocusableActionDetector), findsOneWidget);
    // The press now runs on the shared motion preset.
    double pressScale() => tester
        .widget<MotionBuilder<double>>(find.byType(MotionBuilder<double>))
        .value;
    expect(pressScale(), 1);

    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.byType(SizedBox)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(pressScale(), 0.98);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressScale(), 1);
  });

  testWidgets('a poster has a hairline in dark and none in light', (
    WidgetTester tester,
  ) async {
    Future<double?> hairline(ThemeData theme, Key key) async {
      await tester.pumpWidget(
        _app(
          theme: theme,
          home: Theme(
            key: key,
            data: theme,
            child: const Scaffold(
              body: Center(
                child: AppNetworkImage(url: '', width: 40, height: 60),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final Container frame = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(AppNetworkImage),
              matching: find.byType(Container),
            )
            .first,
      );
      final Decoration? decoration = frame.foregroundDecoration;
      return decoration is BoxDecoration
          ? decoration.border?.top.width
          : null;
    }

    expect(await hairline(AppTheme.dark, const ValueKey('dark')), 0.8);
    expect(await hairline(AppTheme.light, const ValueKey('light')), isNull);
  });

  testWidgets('reduce motion applies the change without a snapshot', (
    WidgetTester tester,
  ) async {
    bool applied = false;
    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SnapshotBoundary(
            child: Builder(
              builder: (BuildContext context) {
                captured = context;
                return const Scaffold(body: SizedBox.expand());
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await SnapshotTransition.run(
      captured,
      apply: () async => applied = true,
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(applied, isTrue);
    expect(snapshotTransitionRunning, isFalse);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('the still frame is on screen before the change applies', (
    WidgetTester tester,
  ) async {
    final Completer<bool> coveredDuringApply = Completer<bool>();
    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        home: SnapshotBoundary(
          child: Builder(
            builder: (BuildContext context) {
              captured = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Future<void> change = SnapshotTransition.run(
      captured,
      apply: () async {
        coveredDuringApply.complete(snapshotTransitionRunning);
      },
    );
    // One frame: the capture and the change are now both on screen.
    await tester.pump();
    expect(coveredDuringApply.isCompleted, isTrue);
    expect(await coveredDuringApply.future, isTrue);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await change;
    expect(snapshotTransitionRunning, isFalse);
  });

  testWidgets('a theme change applies even when the capture is unavailable', (
    WidgetTester tester,
  ) async {
    bool applied = false;
    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        home: SnapshotBoundary(
          child: Builder(
            builder: (BuildContext context) {
              captured = context;
              return const Scaffold(body: SizedBox.expand());
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await SnapshotTransition.run(
      captured,
      apply: () async => applied = true,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(applied, isTrue);
    expect(snapshotTransitionRunning, isFalse);
  });
}
