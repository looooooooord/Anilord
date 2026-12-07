import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/episode_number.dart';
import 'package:anilord/core/images/cover_palette.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/title_affinity.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/details/domain/franchise.dart';
import 'package:anilord/features/details/presentation/widgets/poster_viewer.dart';
import 'package:anilord/features/library/presentation/widgets/library_morph_icon.dart';

AnimeSummary _summary(
  String title, {
  String key = 'k',
  AnimeType type = AnimeType.tv,
  int? year,
}) => AnimeSummary(
  ref: AnimeRef(sourceId: 'src', key: key),
  title: title,
  coverUrl: '',
  type: type,
  year: year,
);

Uint8List _solid(int r, int g, int b, {int count = 64}) {
  final Uint8List bytes = Uint8List(count * 4);
  for (int i = 0; i < count; i++) {
    bytes[i * 4] = r;
    bytes[i * 4 + 1] = g;
    bytes[i * 4 + 2] = b;
    bytes[i * 4 + 3] = 255;
  }
  return bytes;
}

void main() {
  group('cover accent', () {
    test('a garish colour is clamped to a calm chroma and tone', () {
      const Color garish = Color(0xFFFF0000);
      final Color dark = CoverPalette.soft(garish, Brightness.dark);
      final Color light = CoverPalette.soft(garish, Brightness.light);
      expect(Hct.fromInt(dark.toARGB32()).chroma, lessThanOrEqualTo(28));
      expect(Hct.fromInt(light.toARGB32()).chroma, lessThanOrEqualTo(28));
      expect(Hct.fromInt(dark.toARGB32()).tone, closeTo(36, 1));
      expect(Hct.fromInt(light.toARGB32()).tone, closeTo(82, 1));
    });

    test('a grey artwork stays neutral instead of turning into a hue', () {
      final Color grey = CoverPalette.soft(
        const Color(0xFF8C8C8C),
        Brightness.dark,
      );
      expect(Hct.fromInt(grey.toARGB32()).chroma, lessThan(8));
    });

    test('the dominant colour comes from a background isolate', () async {
      final Color? red = await CoverPalette.dominantOf(_solid(220, 20, 20));
      expect(red, isNotNull);
      final Hct hct = Hct.fromInt(red!.toARGB32());
      expect(hct.hue, anyOf(lessThan(30.0), greaterThan(330.0)));

      final Color? blue = await CoverPalette.dominantOf(_solid(20, 40, 200));
      expect(blue, isNotNull);
      expect(Hct.fromInt(blue!.toARGB32()).hue, inInclusiveRange(195, 290));

      expect(await CoverPalette.dominantOf(Uint8List(0)), isNull);
    });

    test('an answer is cached by the cover url hash', () async {
      CoverPalette.forgetAll();
      const String url = 'https://example.invalid/a.jpg';
      expect(CoverPalette.remembers(url), isFalse);
      expect(CoverPalette.known(url), isNull);
      // An empty url answers nothing and is never stored.
      expect(await CoverPalette.accentOf(''), isNull);
      expect(CoverPalette.remembers(''), isFalse);
    });
  });

  group('episode numbers', () {
    test('Arabic-Indic and Latin digits read alike', () {
      expect(parseEpisodeNumber('٧'), 7);
      expect(parseEpisodeNumber('۱۲'), 12);
      expect(parseEpisodeNumber('1٢'), 12);
      expect(parseEpisodeNumber(' 12 '), 12);
      expect(parseEpisodeNumber('1-2'), 12);
      expect(parseEpisodeNumber('007'), 7);
    });

    test('anything that is not a number is refused', () {
      expect(parseEpisodeNumber(''), isNull);
      expect(parseEpisodeNumber('حلقة 4'), isNull);
      expect(parseEpisodeNumber('4.5'), isNull);
      expect(parseEpisodeNumber('1234567890'), isNull);
    });
  });

  group('title affinity', () {
    test('season markers are dropped before comparing', () {
      expect(
        TitleAffinity.stem('One Piece Season 2'),
        TitleAffinity.stem('one piece'),
      );
      expect(
        TitleAffinity.similarity('ون بيس الموسم الثاني', 'ون بيس'),
        greaterThan(0.6),
      );
      expect(TitleAffinity.season('ون بيس الموسم الثاني'), 2);
      expect(TitleAffinity.season('One Piece Part 3'), 3);
      expect(TitleAffinity.season('ون بيس'), 1);
    });
  });

  group('franchise chips', () {
    test('seasons order by number and films come after them', () {
      final AnimeSummary subject = _summary('ون بيس الموسم الثاني', key: 'b');
      final List<FranchiseEntry> entries = franchiseOf(subject, <AnimeSummary>[
        _summary('ون بيس', key: 'a'),
        _summary('فيلم ون بيس', key: 'c', type: AnimeType.movie),
        _summary('عنوان آخر تماما', key: 'd'),
      ]);
      expect(entries, hasLength(3));
      expect(entries.first.anime.ref.key, 'a');
      expect(entries.first.season, 1);
      expect(entries[1].anime.ref.key, 'b');
      expect(entries.last.anime.type, AnimeType.movie);
      expect(entries.every((FranchiseEntry e) => e.anime.ref.key != 'd'), isTrue);
    });

    test('a work with no siblings shows no chips', () {
      final AnimeSummary subject = _summary('عمل منفرد', key: 'a');
      expect(
        franchiseOf(subject, <AnimeSummary>[
          _summary('شيء آخر', key: 'b'),
        ]),
        isEmpty,
      );
    });

    test('the current work is found in its own row', () {
      final AnimeSummary subject = _summary('ون بيس', key: 'a');
      final List<FranchiseEntry> entries = franchiseOf(subject, <AnimeSummary>[
        _summary('ون بيس الموسم الثالث', key: 'c'),
      ]);
      expect(selectedEntry(entries, subject.ref)?.anime.ref.key, 'a');
    });
  });

  group('library morph icon', () {
    Widget app(Widget child, {bool reduce = false}) => ProviderScope(
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

    testWidgets('it starts as the outline bookmark and morphs when added', (
      WidgetTester tester,
    ) async {
      Widget build(bool active) => app(
        LibraryMorphIcon(
          active: active,
          activeIcon: PhosphorIconsFill.bookmarks,
        ),
      );
      await tester.pumpWidget(build(false));
      expect(find.byIcon(PhosphorIconsRegular.bookmarkSimple), findsOneWidget);

      await tester.pumpWidget(build(true));
      await tester.pump(const Duration(milliseconds: 140));
      expect(find.byIcon(PhosphorIconsFill.bookmarks), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsFill.bookmarks), findsOneWidget);
    });

    testWidgets('reduce-motion swaps without the pop', (
      WidgetTester tester,
    ) async {
      Widget build(bool active) => app(
        LibraryMorphIcon(
          active: active,
          activeIcon: PhosphorIconsFill.bookmarks,
        ),
        reduce: true,
      );
      await tester.pumpWidget(build(false));
      await tester.pumpWidget(build(true));
      // One frame is enough: no pop is played under reduce-motion.
      await tester.pump();
      expect(find.byIcon(PhosphorIconsFill.bookmarks), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byIcon(PhosphorIconsRegular.bookmarkSimple), findsNothing);
    });
  });

  group('poster viewer', () {
    testWidgets('it opens over the page and closes on a downward swipe', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (BuildContext context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showPoster(
                      context,
                      url: 'https://example.invalid/poster.jpg',
                      tag: 'hero-poster:test',
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);

      await tester.dragFrom(
        const Offset(200, 300),
        const Offset(0, 260),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
    });
  });
}
