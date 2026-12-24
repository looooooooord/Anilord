import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/player/domain/player_chrome.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/player/presentation/widgets/player_controls.dart';
import 'package:anilord/features/player/presentation/widgets/player_sheets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  required Widget home,
  List<dynamic> overrides = const <dynamic>[],
  Size size = const Size(900, 420),
}) async {
  // A new app per test: clear any popup queue left by the previous test.
  AppSheets.debugResetQueue();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ProviderContainer container = ProviderContainer(
    overrides: <dynamic>[
      sharedPreferencesProvider.overrideWithValue(prefs),
      ...overrides,
    ].cast(),
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.dark,
        home: home,
      ),
    ),
  );
  return container;
}

PlayerSheetSnapshot _snapshot() => const PlayerSheetSnapshot(
  serverCount: 3,
  serverIndex: 0,
  qualityHeights: <int>[1080, 720, 480],
  selectedHeight: 720,
  autoQuality: false,
  subtitles: <VideoSubtitle>[
    VideoSubtitle(url: 'https://cdn.example/ar.vtt', language: 'العربية'),
    VideoSubtitle(url: 'https://cdn.example/en.vtt', language: 'English'),
  ],
  subtitleLanguage: 'العربية',
  audioLabels: <String>['العربية', '日本語'],
  audioIndex: 0,
  speed: 1,
  fit: PlayerFit.contain,
  nightWarmth: 0,
  autoPlayNext: true,
  skipIntro: true,
  skipOutro: true,
  loudnessNormalize: false,
  dialogueBoost: false,
  backgroundAudio: false,
  rotationLocked: false,
);

void main() {
  testWidgets('settings sheet shows clear sections and applies changes live', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<PlayerSheetSnapshot> notifier =
        ValueNotifier<PlayerSheetSnapshot>(_snapshot());
    addTearDown(notifier.dispose);
    final List<String> calls = <String>[];
    final PlayerSheetActions actions = PlayerSheetActions(
      onSelectServer: (int index) => calls.add('server:$index'),
      onSelectQuality: (int height) => calls.add('quality:$height'),
      onToggleAutoQuality: (bool value) => calls.add('auto:$value'),
      onSelectSubtitle: (String? language) => calls.add('sub:$language'),
      onSelectAudio: (int index) => calls.add('audio:$index'),
      onSpeed: (double speed) => calls.add('speed:$speed'),
      onFit: (PlayerFit fit) => calls.add('fit:${fit.name}'),
      onNightWarmth: (double value) => calls.add('night:$value'),
      onToggleAutoPlayNext: (bool value) => calls.add('next:$value'),
      onToggleSkipIntro: (bool value) => calls.add('intro:$value'),
      onToggleSkipOutro: (bool value) => calls.add('outro:$value'),
      onToggleLoudness: (bool value) => calls.add('loudness:$value'),
      onToggleDialogue: (bool value) => calls.add('dialogue:$value'),
      onToggleBackgroundAudio: (bool value) => calls.add('bg:$value'),
      onToggleRotationLock: (bool value) => calls.add('rot:$value'),
    );

    await _pumpApp(
      tester,
      size: const Size(640, 360),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(
                showPlayerSettingsSheet(
                  context,
                  subtitle: 'الحلقة 1',
                  listenable: notifier,
                  actions: actions,
                ),
              ),
              child: const Text('open-settings'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open-settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Sections are all present and the sheet floats inside the small screen.
    for (final String section in <String>[
      'السيرفر',
      'الجودة',
      'السرعة',
      'الترجمة',
      'الصوت',
      'الصورة',
      'خيارات',
    ]) {
      expect(find.text(section), findsOneWidget);
    }
    final Rect sheet = tester.getRect(find.byType(Sheet));
    expect(sheet.left, greaterThan(0));
    expect(sheet.right, lessThan(640));
    expect(sheet.top, greaterThanOrEqualTo(0));
    expect(sheet.bottom, lessThanOrEqualTo(360));
    final Iterable<Material> materials = tester.widgetList<Material>(
      find.descendant(of: find.byType(Sheet), matching: find.byType(Material)),
    );
    expect(
      materials.any((Material m) => m.color != null && m.color != Colors.black),
      isTrue,
    );

    await tester.ensureVisible(find.text('سيرفر 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سيرفر 2'));
    await tester.ensureVisible(find.text('1.5×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5×'));
    await tester.ensureVisible(find.text('جودة تلقائية ذكية').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('جودة تلقائية ذكية').first);
    await tester.pump();
    expect(calls, containsAll(<String>['server:1', 'speed:1.5', 'auto:true']));
    expect(tester.takeException(), isNull);

    // Closing leaves no overlay behind.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Sheet), findsNothing);
  });

  testWidgets('episodes panel shows statuses, seasons and jump field', (
    WidgetTester tester,
  ) async {
    const AnimeRef anime = AnimeRef(sourceId: 's', key: 'a');
    const AnimeSummary summary = AnimeSummary(
      ref: anime,
      title: 'أنمي',
      coverUrl: '',
    );
    Episode episode(int number, {String? title}) => Episode(
      ref: EpisodeRef(sourceId: 's', animeKey: 'a', key: 'e$number'),
      number: number,
      title: title,
    );
    final List<Episode> episodes = <Episode>[
      episode(1),
      episode(2),
      episode(3, title: 'الموسم 2 - الحلقة 3'),
    ];
    final List<WatchProgress> progress = <WatchProgress>[
      WatchProgress(
        animeRef: anime,
        episodeRef: episodes[0].ref,
        episodeNumber: 1,
        positionMs: 1200000,
        durationMs: 1440000,
        isWatched: true,
        updatedAt: DateTime(2026, 12, 20),
      ),
      WatchProgress(
        animeRef: anime,
        episodeRef: episodes[2].ref,
        episodeNumber: 3,
        positionMs: 300000,
        durationMs: 1440000,
        isWatched: false,
        updatedAt: DateTime(2026, 12, 21),
      ),
    ];
    final List<DownloadItem> downloads = <DownloadItem>[
      DownloadItem(
        id: 'd1',
        anime: summary,
        episodeRef: episodes[2].ref,
        episodeNumber: 3,
        episodeTitle: null,
        quality: '720p',
        status: DownloadStatus.completed,
      ),
    ];
    Episode? selected;
    await _pumpApp(
      tester,
      size: const Size(900, 420),
      overrides: <dynamic>[
        watchProgressProvider.overrideWith(
          (Ref ref) => Stream<List<WatchProgress>>.value(progress),
        ),
        downloadItemsProvider.overrideWith(
          (Ref ref) => Stream<List<DownloadItem>>.value(downloads),
        ),
      ],
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => unawaited(
                showPlayerEpisodesSheet(
                  context,
                  episodes: episodes,
                  current: episodes[1].ref,
                  currentNumber: 2,
                  isMovie: false,
                  onSelect: (Episode value) => selected = value,
                ),
              ),
              child: const Text('open-episodes'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-episodes'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('الحلقات'), findsOneWidget);
    expect(find.text('تمت المشاهدة'), findsOneWidget);
    expect(find.text('الحالية'), findsOneWidget);
    expect(find.text('كل المواسم'), findsOneWidget);
    expect(find.text('الموسم 2'), findsOneWidget);
    // The third episode is in season 2; filter to it and check its status.
    await tester.tap(find.text('الموسم 2'));
    await tester.pumpAndSettle();
    expect(find.text('جارٍ المشاهدة'), findsOneWidget);
    await tester.tap(find.text('كل المواسم'));
    await tester.pumpAndSettle();

    // Jump to episode 3, then open it.
    await tester.enterText(find.byType(TextField), '3');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('الحلقة 3'));
    await tester.pumpAndSettle();
    expect(selected?.ref, episodes[2].ref);
    expect(find.byType(Sheet), findsNothing);
  });

  testWidgets('center control shows play, pause, loading and failure states', (
    WidgetTester tester,
  ) async {
    int taps = 0;
    Future<void> pump(PlayerCenterState state) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PlayerCenterControl(state: state, onTap: () => taps++),
          ),
        ),
      ),
    );

    await pump(PlayerCenterState.play);
    expect(find.byIcon(AppIcons.playFill), findsOneWidget);
    await tester.tap(find.byType(PlayerCenterControl));
    expect(taps, 1);

    await pump(PlayerCenterState.pause);
    expect(find.byIcon(AppIcons.pauseFill), findsOneWidget);

    await pump(PlayerCenterState.loading);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await pump(PlayerCenterState.failure);
    expect(find.byIcon(AppIcons.warningCircle), findsOneWidget);
    await tester.tap(find.byType(PlayerCenterControl));
    expect(taps, 2);
  });

  testWidgets('orientation restores on dispose and after rotation lock', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    final PlayerChrome chrome = PlayerChrome(
      setOrientations: (List<DeviceOrientation> values) async {
        calls.add(values.map((DeviceOrientation e) => e.name).join(','));
      },
      setUiMode: (SystemUiMode mode) async => calls.add(mode.name),
    );
    await tester.pumpWidget(MaterialApp(home: _ChromeHarness(chrome: chrome)));
    await tester.pump();
    expect(calls, contains('landscapeLeft,landscapeRight'));
    await chrome.lock(DeviceOrientation.landscapeLeft);
    calls.clear();
    // Leaving the player runs dispose, which restores portrait every time.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(calls, <String>['portraitUp', 'edgeToEdge']);
  });
}

class _ChromeHarness extends StatefulWidget {
  const _ChromeHarness({required this.chrome});

  final PlayerChrome chrome;

  @override
  State<_ChromeHarness> createState() => _ChromeHarnessState();
}

class _ChromeHarnessState extends State<_ChromeHarness> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.chrome.enter());
  }

  @override
  void dispose() {
    unawaited(widget.chrome.restore());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.shrink());
}
