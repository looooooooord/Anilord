import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/latest/presentation/widgets/continue_watching_row.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';

const AnimeRef _anime = AnimeRef(sourceId: 's', key: 'anime');

WatchProgress _progress() => WatchProgress(
  animeRef: _anime,
  episodeRef: const EpisodeRef(sourceId: 's', animeKey: 'anime', key: 'ep-1'),
  episodeNumber: 1,
  positionMs: 60000,
  durationMs: 300000,
  isWatched: false,
  updatedAt: DateTime(2026, 1, 1),
  animeTitle: 'Title',
);

void main() {
  group('ContinueWatchingController', () {
    late SharedPreferences preferences;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      preferences = await SharedPreferences.getInstance();
    });

    ProviderContainer container() {
      final ProviderContainer c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          watchProgressProvider.overrideWith(
            (Ref ref) =>
                Stream<List<WatchProgress>>.value(<WatchProgress>[_progress()]),
          ),
          visibleSourceIdsProvider.overrideWithValue(<String>{'s'}),
        ],
      );
      addTearDown(c.dispose);
      // Riverpod pauses a provider nobody listens to, so the progress stream
      // only flows once the shelf itself is observed.
      final sub = c.listen(
        continueWatchingProvider,
        (
          AsyncValue<List<ContinueWatchingEntry>>? previous,
          AsyncValue<List<ContinueWatchingEntry>> next,
        ) {},
      );
      addTearDown(sub.close);
      return c;
    }

    /// The shelf composes itself from the progress stream, which answers a
    /// microtask after the notifier's first build.
    Future<List<ContinueWatchingEntry>> shelf(ProviderContainer c) async {
      await c.read(continueWatchingProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return c.read(continueWatchingProvider).value!;
    }

    test(
      'hide fades the card out first, then removes and remembers it',
      () async {
        final ProviderContainer c = container();
        expect(await shelf(c), hasLength(1));

        final ContinueWatchingController controller = c.read(
          continueWatchingProvider.notifier,
        );
        final Future<void> removal = controller.hide(_anime);

        // While the fade runs the card is still on screen, marked as leaving.
        final List<ContinueWatchingEntry> during = c
            .read(continueWatchingProvider)
            .value!;
        expect(during, hasLength(1));
        expect(during.single.leaving, isTrue);

        await removal;
        expect(c.read(continueWatchingProvider).value, isEmpty);
        expect(
          preferences.getStringList(StorageKeys.continueWatchingHidden),
          <String>[_anime.opaque],
        );
      },
    );

    test('restore puts it back and forgets the hidden flag', () async {
      final ProviderContainer c = container();
      await shelf(c);
      final ContinueWatchingController controller = c.read(
        continueWatchingProvider.notifier,
      );
      await controller.hide(_anime);
      expect(c.read(continueWatchingProvider).value, isEmpty);

      await controller.restore(_anime);

      expect(c.read(continueWatchingProvider).value, hasLength(1));
      expect(
        preferences.getStringList(StorageKeys.continueWatchingHidden),
        isEmpty,
      );
    });

    test('a hidden title stays hidden in a later session', () async {
      final ProviderContainer first = container();
      await shelf(first);
      await first.read(continueWatchingProvider.notifier).hide(_anime);

      final ProviderContainer second = container();
      expect(await shelf(second), isEmpty);
    });
  });

  group('ContinueWatchingRow', () {
    testWidgets('removing from the sheet keeps the page underneath', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(preferences),
            watchProgressProvider.overrideWith(
              (Ref ref) => Stream<List<WatchProgress>>.value(<WatchProgress>[
                _progress(),
              ]),
            ),
            visibleSourceIdsProvider.overrideWithValue(<String>{'s'}),
          ],
          child: ToastificationWrapper(
            child: MaterialApp(
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              // The row lives in a nested navigator, like the tab shell: the
              // sheet must close on the root one, not pop the page it covers.
              home: Navigator(
                onGenerateRoute: (RouteSettings settings) =>
                    MaterialPageRoute<void>(
                      settings: settings,
                      builder: (BuildContext context) => const Scaffold(
                        body: SafeArea(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text('base page'),
                              ContinueWatchingRow(),
                            ],
                          ),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Title'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from continue watching'));
      await tester.pump();
      await tester.pump(AppDurations.sheetClose);
      await tester.pump(AppDurations.fast);
      // The undo toast lives three seconds; let it retire before the tree is
      // torn down or the test binding reports its timer.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('base page'), findsOneWidget);
      expect(find.text('Title'), findsNothing);
      expect(
        preferences.getStringList(StorageKeys.continueWatchingHidden),
        <String>[_anime.opaque],
      );
    });
  });
}
