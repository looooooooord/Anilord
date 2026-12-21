import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toastification/toastification.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/app_button.dart';
import 'package:anilord/core/widgets/app_offline_strip.dart';
import 'package:anilord/core/widgets/app_text_field.dart';
import 'package:anilord/core/widgets/app_toast.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double high = la > lb ? la : lb;
  final double low = la > lb ? lb : la;
  return (high + 0.05) / (low + 0.05);
}

Widget _wrap(
  Widget home, {
  ThemeData? theme,
  Locale locale = const Locale('ar'),
}) {
  return ProviderScope(
    overrides: [dataSaverActiveProvider.overrideWithValue(false)],
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: home,
    ),
  );
}

void main() {
  group('design tokens', () {
    test('all three themes keep readable body contrast (WCAG AA)', () {
      for (final ThemeData theme in <ThemeData>[
        AppTheme.light,
        AppTheme.dark,
        AppTheme.black,
      ]) {
        final ColorScheme scheme = theme.colorScheme;
        expect(
          _contrast(theme.textTheme.bodyMedium!.color!, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(theme.textTheme.bodyLarge!.color!, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('black theme is true black and error is distinct from brand red', () {
      expect(AppTheme.black.scaffoldBackgroundColor, AppColors.splashDark);
      expect(AppTheme.light.colorScheme.error, isNot(AppColors.brandRed));
      expect(AppTheme.dark.colorScheme.error, isNot(AppColors.brandRed));
      expect(AppSemanticColors.light.success, isNot(AppSemanticColors.light.error));
      expect(AppTheme.light.textTheme.bodyMedium?.fontFamily, contains('IBMPlex'));
      expect(AppTheme.dark.disabledColor.a, lessThan(0.5));
    });

    test('semantic palette exposes error and info in every brightness', () {
      for (final AppSemanticColors semantic in <AppSemanticColors>[
        AppSemanticColors.light,
        AppSemanticColors.dark,
      ]) {
        expect(semantic.error, isNot(semantic.info));
        expect(semantic.warning, isNot(semantic.success));
      }
    });
  });

  group('AppButton', () {
    testWidgets('keeps the label width while loading and blocks taps', (
      WidgetTester tester,
    ) async {
      final List<int> taps = <int>[];
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Center(
              child: AppButton(
                label: 'مشاهدة',
                onPressed: () => taps.add(1),
              ),
            ),
          ),
        ),
      );
      final Size idle = tester.getSize(find.byType(FilledButton));
      expect(idle.height, AppSizes.buttonHeight);

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Center(
              child: AppButton(
                label: 'مشاهدة',
                loading: true,
                onPressed: () => taps.add(1),
              ),
            ),
          ),
        ),
      );
      final Size busy = tester.getSize(find.byType(FilledButton));
      expect(busy.width, closeTo(idle.width, 0.5));
      expect(busy.height, idle.height);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      expect(taps, isEmpty);
    });

    testWidgets('disabled primary is not tappable', (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: Center(
              child: AppButton(label: 'حفظ', onPressed: null),
            ),
          ),
        ),
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });
  });

  group('AppTextField', () {
    testWidgets('available is green with check, taken is error with cross', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: Column(
              children: <Widget>[
                AppTextField(
                  label: 'المستخدم',
                  status: AppFieldStatus.available,
                  statusMessage: 'متوفر',
                ),
                AppTextField(
                  label: 'آخر',
                  status: AppFieldStatus.taken,
                  statusMessage: 'مأخوذ',
                ),
              ],
            ),
          ),
        ),
      );
      final Icon check = tester.widget<Icon>(
        find.byIcon(AppIcons.checkCircleFill).first,
      );
      final Icon cross = tester.widget<Icon>(
        find.byIcon(AppIcons.xCircleFill).first,
      );
      expect(check.color, AppSemanticColors.light.success);
      expect(cross.color, AppSemanticColors.light.error);
      expect(check.color, isNot(AppColors.brandRed));
      expect(find.text('متوفر'), findsOneWidget);
      expect(find.text('مأخوذ'), findsOneWidget);
    });
  });

  group('AppFilterChip', () {
    testWidgets('reports the flipped selection and has a 48dp target', (
      WidgetTester tester,
    ) async {
      bool? result;
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Center(
              child: AppFilterChip(
                label: 'أكشن',
                selected: false,
                onSelected: (bool value) => result = value,
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AppFilterChip)).height,
        greaterThanOrEqualTo(AppSizes.touchTarget),
      );
      await tester.tap(find.byType(AppFilterChip));
      expect(result, isTrue);
    });
  });

  group('AppToast', () {
    setUp(AppToast.resetForTests);

    testWidgets('a new toast replaces the old one and duplicates are suppressed', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ToastificationWrapper(
          child: _wrap(
            Scaffold(
              body: Builder(
                builder: (BuildContext context) => Column(
                  children: <Widget>[
                    TextButton(
                      onPressed: () => AppToast.show(context, 'الأول'),
                      child: const Text('one'),
                    ),
                    TextButton(
                      onPressed: () => AppToast.show(context, 'الثاني'),
                      child: const Text('two'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('one'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('الأول'), findsOneWidget);

      await tester.tap(find.text('two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('الأول'), findsNothing);
      expect(find.text('الثاني'), findsOneWidget);

      await tester.tap(find.text('two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('الثاني'), findsOneWidget);

      // Let the auto-close timer finish so no timers stay pending.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });

  group('shared states', () {
    testWidgets('offline strip appears only when offline', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [offlineProvider.overrideWithValue(false)],
          child: _wrap(const Scaffold(body: AppOfflineStrip())),
        ),
      );
      expect(find.textContaining('اتصال'), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [offlineProvider.overrideWithValue(true)],
          child: _wrap(const Scaffold(body: AppOfflineStrip())),
        ),
      );
      await tester.pump();
      expect(find.textContaining('اتصال'), findsOneWidget);
    });

    testWidgets('switching theme and locale leaves no blocking overlay', (
      WidgetTester tester,
    ) async {
      Widget build({required ThemeData theme, required Locale locale}) => _wrap(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () {},
                child: Text(
                  MaterialLocalizations.of(context).okButtonLabel,
                ),
              ),
            ),
          ),
        ),
        theme: theme,
        locale: locale,
      );

      await tester.pumpWidget(
        build(theme: AppTheme.light, locale: const Locale('ar')),
      );
      await tester.pumpAndSettle();
      final int overlaysBefore = find.byType(Overlay).evaluate().length;
      await tester.pumpWidget(
        build(theme: AppTheme.black, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Overlay).evaluate().length, overlaysBefore);
      expect(find.text('OK'), findsWidgets);
      // The first button reacts, so nothing is left covering or blocking it.
      await tester.tap(find.byType(FilledButton).first);
    });

    testWidgets('latest card shows new badge and movie label', (
      WidgetTester tester,
    ) async {
      final LatestEpisode movie = LatestEpisode(
        animeRef: const AnimeRef(sourceId: 'test', key: 'movie'),
        animeTitle: 'فيلم تجريبي',
        episodeRef: const EpisodeRef(
          sourceId: 'test',
          animeKey: 'movie',
          key: 'ep-1',
        ),
        episodeNumber: 1,
        coverUrl: '',
        releasedAt: DateTime.now(),
      );
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: AnimeListCard.episode(
              episode: movie,
              onTap: () {},
              onLongPress: () {},
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey<String>('new-badge')), findsOneWidget);
      expect(find.textContaining('فيلم'), findsWidgets);
      expect(find.textContaining('الحلقة 1'), findsNothing);
    });
  });
}
