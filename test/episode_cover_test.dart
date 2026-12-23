import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/support/cover_placeholder.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => ProviderScope(
  overrides: [dataSaverActiveProvider.overrideWithValue(false)],
  child: MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  final CoverPlaceholderDetector detector = CoverPlaceholderDetector.instance;

  setUp(() {
    detector.reset();
    EpisodeCover.clearCache();
  });

  test(
    'placeholder patterns, repetition, failures and tiny images are known bad',
    () {
      expect(detector.isPlaceholder(null), isTrue);
      expect(detector.isPlaceholder('   '), isTrue);
      expect(
        detector.isPlaceholder('https://cdn.test/placeholder.png'),
        isTrue,
      );
      expect(detector.isPlaceholder('https://cdn.test/no-image.jpg'), isTrue);
      expect(
        detector.isPlaceholder(
          'https://cdn.test/thumbnails/blank.jpg',
          sourceId: 'cartoon-x',
        ),
        isTrue,
      );
      expect(
        detector.isPlaceholder(
          'https://cdn.test/episode-placeholder/1.jpg',
          sourceId: 'catalogue-main',
        ),
        isTrue,
      );
      expect(
        detector.isPlaceholder('https://cdn.test/real-cover.jpg'),
        isFalse,
      );

      // The same URL reused by several unrelated titles becomes a placeholder.
      for (int i = 0; i < CoverPlaceholderDetector.repeatedThreshold - 1; i++) {
        expect(
          detector.register(
            'https://cdn.test/shared.jpg',
            sourceId: 'catalogue-main',
            animeKey: 'title-$i',
          ),
          isFalse,
        );
      }
      expect(
        detector.register(
          'https://cdn.test/shared.jpg',
          sourceId: 'catalogue-main',
          animeKey: 'title-last',
        ),
        isTrue,
      );
      expect(
        detector.isKnownBad(
          'https://cdn.test/shared.jpg',
          sourceId: 'catalogue-main',
        ),
        isTrue,
      );

      // A URL that failed once is skipped afterwards.
      expect(detector.markFailed('https://cdn.test/404.jpg'), isTrue);
      expect(detector.isKnownBad('https://cdn.test/404.jpg'), isTrue);

      // A tiny or blank decoded image is not a usable cover.
      expect(
        detector.registerDecodedSize(
          'https://cdn.test/tiny.jpg',
          width: 12,
          height: 12,
        ),
        isTrue,
      );
      expect(detector.isKnownBad('https://cdn.test/tiny.jpg'), isTrue);
      expect(
        detector.registerDecodedSize(
          'https://cdn.test/wide.jpg',
          width: 640,
          height: 360,
        ),
        isFalse,
      );
    },
  );

  test(
    'fallback chain resolves episode, wide, poster and skips placeholders',
    () {
      final List<String> chain = EpisodeCover.resolveCandidates(
        episodeUrl: 'https://cdn.test/ep.jpg',
        wideUrl: 'https://cdn.test/wide.jpg',
        posterUrl: 'https://cdn.test/poster.jpg',
        sourceId: 'catalogue-main',
        animeKey: 'a',
      );
      expect(chain, <String>[
        'https://cdn.test/ep.jpg',
        'https://cdn.test/wide.jpg',
        'https://cdn.test/poster.jpg',
      ]);

      final List<String> missingEpisode = EpisodeCover.resolveCandidates(
        episodeUrl: 'https://cdn.test/placeholder.jpg',
        wideUrl: 'https://cdn.test/wide.jpg',
        posterUrl: 'https://cdn.test/poster.jpg',
        sourceId: 'catalogue-main',
        animeKey: 'a',
      );
      expect(missingEpisode, <String>[
        'https://cdn.test/wide.jpg',
        'https://cdn.test/poster.jpg',
      ]);

      final List<String> posterOnly = EpisodeCover.resolveCandidates(
        episodeUrl: '',
        wideUrl: null,
        posterUrl: 'https://cdn.test/poster.jpg',
      );
      expect(posterOnly, <String>['https://cdn.test/poster.jpg']);
    },
  );

  testWidgets('missing episode cover uses the wide image, then the poster', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: '',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
        ),
      ),
    );
    expect(
      tester.widget<AppNetworkImage>(find.byType(AppNetworkImage)).url,
      'https://cdn.test/wide.jpg',
    );

    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/no-image.jpg',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
          key: ValueKey<String>('second'),
        ),
      ),
    );
    expect(
      tester.widget<AppNetworkImage>(find.byType(AppNetworkImage)).url,
      'https://cdn.test/wide.jpg',
    );

    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: '',
          wideUrl: '',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
          key: ValueKey<String>('third'),
        ),
      ),
    );
    expect(find.byType(AppNetworkImage), findsNWidgets(2));
    for (final AppNetworkImage image in tester.widgetList<AppNetworkImage>(
      find.byType(AppNetworkImage),
    )) {
      expect(image.url, 'https://cdn.test/poster.jpg');
    }
  });

  testWidgets('no image at all shows a neutral placeholder, never empty', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/placeholder.png',
          wideUrl: '',
          posterUrl: 'https://cdn.test/blank.jpg',
          width: 128,
          height: 72,
        ),
      ),
    );
    expect(find.byType(AppNetworkImage), findsNothing);
    expect(find.byIcon(AppIcons.image), findsOneWidget);
    expect(tester.getSize(find.byType(EpisodeCover)), const Size(128, 72));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed load advances to the next fallback without resizing', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/ep-breaks.jpg',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 160,
          height: 90,
        ),
      ),
    );
    final Size before = tester.getSize(find.byType(EpisodeCover));
    final AppNetworkImage first = tester.widget<AppNetworkImage>(
      find.byType(AppNetworkImage),
    );
    expect(first.url, 'https://cdn.test/ep-breaks.jpg');

    first.onError?.call(Exception('404'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final AppNetworkImage second = tester.widget<AppNetworkImage>(
      find.byType(AppNetworkImage).first,
    );
    expect(second.url, 'https://cdn.test/wide.jpg');
    expect(tester.getSize(find.byType(EpisodeCover)), before);

    second.onError?.call(Exception('404'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final AppNetworkImage third = tester.widget<AppNetworkImage>(
      find.byType(AppNetworkImage).first,
    );
    expect(third.url, 'https://cdn.test/poster.jpg');
    expect(tester.getSize(find.byType(EpisodeCover)), before);
  });

  testWidgets('poster in a wide slot is fitted, never stretched', (
    WidgetTester tester,
  ) async {
    // Extreme ratio: blurred copy behind a centered 2:3 poster. The slot
    // itself keeps its exact dimensions.
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          posterUrl: 'https://cdn.test/portrait-poster.jpg',
          width: 320,
          height: 90,
          key: ValueKey<String>('extreme'),
        ),
      ),
    );
    expect(tester.getSize(find.byType(EpisodeCover)), const Size(320, 90));
    expect(find.byType(AspectRatio), findsOneWidget);
    expect(
      tester.widget<AspectRatio>(find.byType(AspectRatio)).aspectRatio,
      closeTo(2 / 3, 0.0001),
    );
    expect(find.byType(ImageFiltered), findsWidgets);
    expect(tester.takeException(), isNull);

    // Moderate ratio: top-center cover fit with no stretch.
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          posterUrl: 'https://cdn.test/portrait-poster.jpg',
          width: 160,
          height: 120,
          key: ValueKey<String>('moderate'),
        ),
      ),
    );
    expect(tester.getSize(find.byType(EpisodeCover)), const Size(160, 120));
    final AppNetworkImage image = tester.widget<AppNetworkImage>(
      find.byType(AppNetworkImage),
    );
    expect(image.fit, BoxFit.cover);
    expect(image.alignment, Alignment.topCenter);
    expect(image.cacheWidth != null && image.cacheHeight != null, isFalse);
  });

  testWidgets('resolved choice stays stable across rebuilds and swaps softly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/ep.jpg',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
        ),
      ),
    );
    final String first = tester
        .widget<AppNetworkImage>(find.byType(AppNetworkImage))
        .url;
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/ep.jpg',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
        ),
      ),
    );
    expect(
      tester.widget<AppNetworkImage>(find.byType(AppNetworkImage)).url,
      first,
    );
    expect(tester.getSize(find.byType(EpisodeCover)), const Size(128, 72));

    // The real episode cover arrives later: same slot, new source.
    await tester.pumpWidget(
      _host(
        const EpisodeCover(
          episodeUrl: 'https://cdn.test/ep-real.jpg',
          wideUrl: 'https://cdn.test/wide.jpg',
          posterUrl: 'https://cdn.test/poster.jpg',
          width: 128,
          height: 72,
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widgetList<AppNetworkImage>(find.byType(AppNetworkImage))
          .any(
            (AppNetworkImage image) =>
                image.url == 'https://cdn.test/ep-real.jpg',
          ),
      isTrue,
    );
    expect(tester.getSize(find.byType(EpisodeCover)), const Size(128, 72));
  });
}
