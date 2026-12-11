import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:floating/floating.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:percent_indicator/percent_indicator.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:anilord/core/sources/support/episode_number.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_options_sheet.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_state_icon.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:anilord/features/player/data/device_status.dart';
import 'package:anilord/features/player/domain/player_clock.dart';
import 'package:anilord/features/player/domain/boost_gesture.dart';
import 'package:anilord/features/player/domain/night_filter.dart';
import 'package:anilord/features/player/domain/player_lifecycle.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/player/domain/player_memory.dart';
import 'package:anilord/features/player/domain/title_card.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/player/domain/player_quality.dart';
import 'package:anilord/features/player/presentation/widgets/player_panels.dart';
import 'package:anilord/features/player/presentation/widgets/player_status_clock.dart';

/// The one popup that can be open: the settings panel or the episode list.
enum _Panel { none, settings, episodes }

/// The one playback state the chrome reads. Loading and buffering share the
/// play button's spinner, so two indicators can never appear at once.
enum _Phase { loading, buffering, playing, paused, ended, error }

class _Candidate {
  const _Candidate(this.server, this.stream);

  final int server;
  final int stream;
}

/// The full-screen player: streaming through media_kit with the source
/// headers, its own controls, gestures, panels, failover and PiP.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({this.opaque, super.key});

  final String? opaque;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver {
  static const List<double> _speeds = <double>[
    0.5,
    0.75,
    1,
    1.25,
    1.5,
    1.75,
    2,
  ];
  static const Duration _hideDelay = Duration(seconds: 3);

  /// Created in [initState]; kept nullable so a native failure never leaves
  /// an unassigned late field behind that would crash `dispose`.
  Player? _playerInstance;
  Player get _player => _playerInstance!;

  VideoController? _video;
  EpisodeRef _episodeRef = const EpisodeRef(
    sourceId: 'unknown',
    animeKey: 'unknown',
    key: '1',
  );
  bool _fatal = false;

  /// True from the first line of `dispose`: the async start must never leave
  /// a player running behind a screen that is already gone.
  bool _disposed = false;
  PlayerLaunch? _launch;

  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;

  Duration _position = Duration.zero;

  /// The position as its own listenable. Only the seek bar and the two time
  /// labels listen to it, so a four-a-second tick never rebuilds the chrome.
  final ValueNotifier<Duration> _positionNow = ValueNotifier<Duration>(
    Duration.zero,
  );
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  bool _playing = false;
  bool _ready = false;
  String? _error;
  bool _software = false;

  bool _overlay = true;
  bool _locked = false;
  bool _lockHint = false;
  Timer? _hideTimer;
  Timer? _lockTimer;

  _Panel _panel = _Panel.none;

  List<VideoServer> _servers = const <VideoServer>[];
  List<_Candidate> _candidates = const <_Candidate>[];

  /// Mirrors that failed in this session; shown subtly and never retried by
  /// the automatic failover.
  final Set<int> _failedServers = <int>{};
  bool _refreshedStreams = false;
  int _candidate = 0;
  int _serverIndex = 0;
  int _streamIndex = 0;
  bool _loading = true;
  bool _switching = false;
  Timer? _stallTimer;

  String? _failPill;
  Timer? _failTimer;

  WatchProgress? _saved;
  bool _resumeHandled = false;
  bool _resumePill = false;
  Duration? _resumeTarget;
  Timer? _resumeTimer;

  List<Episode> _episodes = const <Episode>[];

  /// Episodes whose next-episode card was dismissed in this session.
  final Set<String> _nextDismissedRefs = <String>{};

  /// The title card: once per episode, for the opening seconds only.
  bool _titleCardShown = false;
  bool _titleCardDone = false;
  Timer? _titleCardTimer;

  /// The skip-intro pill: shown at most eight seconds at a time, only inside
  /// the first three minutes and never again once it was used this episode.
  DateTime? _introShownAt;
  Timer? _introTimer;
  bool _introUsed = false;

  double _speed = 1;
  double _boostFrom = 1;
  bool _boosting = false;
  int _boostMultiple = 2;
  BoostGesture? _boostGesture;
  Duration? _sleep;
  Timer? _sleepTimer;
  bool _sleepAtEnd = false;

  String? _subtitleLanguage;
  BoxFit _fit = BoxFit.contain;

  /// What this anime last used, scoped to the signed-in account.
  PlayerMemory _memory = const PlayerMemory();

  /// The landscape side the viewer locked, when they locked one.
  bool _rotationLocked = false;

  /// When the episode ends at the current speed, refreshed only on a seek, a
  /// speed change, a pause or the next whole minute.
  DateTime? _endsAt;
  Timer? _endsTimer;

  double _volume = 0.5;
  double _brightness = 0.5;
  Axis? _drag;
  Offset _dragStart = Offset.zero;
  Duration _dragStartPosition = Duration.zero;
  Duration? _seekPreview;
  int _doubleSide = 0;
  int _doubleTotal = 0;
  Timer? _doubleTimer;

  bool _levelShown = false;
  bool _levelRight = false;
  IconData _levelIcon = PhosphorIconsRegular.speakerHigh;
  double _levelValue = 0;
  Timer? _levelTimer;

  bool _watchedMarked = false;
  bool _libraryMarked = false;
  DateTime? _statsTick;
  bool _statsCounting = false;
  bool _inPip = false;
  bool _pipEntered = false;
  bool _appForeground = true;
  StreamSubscription<PiPStatus>? _pipWatch;
  Timer? _statsFlushTimer;
  Timer? _saveTimer;

  late final ScreenBrightness _brightnessApi = ScreenBrightness();

  /// The one owner of the native player: it creates it, pauses it when the
  /// app leaves the foreground outside PiP, and disposes it with the same
  /// order on every exit path.
  late final PlayerLifecycleController _lifecycle = PlayerLifecycleController(
    create: _createEngine,
    saveProgress: () => _saveProgress(force: true),
    releasePlatform: _releasePlatform,
  );

  AnimeRef get _animeRef => _episodeRef.anime;
  PlayerPreferences get _prefs => ref.read(playerPreferencesProvider);

  /// The episode being played, from the list the catalogue returned.
  Episode? get _currentEpisode {
    for (final Episode episode in _episodes) {
      if (episode.ref == _episodeRef) return episode;
    }
    return null;
  }

  /// The episode's own number. The reference key is an opaque source handle
  /// and must never be read as a number; only the catalogue's own value (or a
  /// number carried by the title) is shown.
  int get _episodeNumber {
    final Episode? current = _currentEpisode;
    if (current != null) return current.number;
    final int saved = _saved?.episodeNumber ?? 0;
    if (saved > 0) return saved;
    return resolveEpisodeNumber(key: _episodeRef.key);
  }

  bool get _isMovie => _launch?.anime.type == AnimeType.movie;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);

    // Settings changed while the player is open apply immediately instead of
    // waiting for the next launch.
    ref.listenManual<PlayerPreferences>(playerPreferencesProvider, (
      PlayerPreferences? previous,
      PlayerPreferences next,
    ) {
      if (!mounted) return;
      // A work that remembers its own speed keeps it; the global setting is
      // the default for everything else.
      if (next.speed != _speed && _memory.speed == null) {
        setState(() => _speed = next.speed);
        unawaited(_player.setRate(next.speed));
        _refreshEndTime();
      }
      if (previous == null ||
          next.subtitleSize != previous.subtitleSize ||
          next.subtitleColor != previous.subtitleColor ||
          next.subtitleBackground != previous.subtitleBackground ||
          next.gestures != previous.gestures) {
        setState(() {});
      }
    });

    unawaited(_start());
  }

  /// Everything the player needs, in a block that can fail without taking the
  /// whole route (and the app's orientation) down with it.
  Future<void> _start() async {
    try {
      final GoRouterState route = GoRouterState.of(context);
      _episodeRef =
          EpisodeRef.parse(widget.opaque ?? route.pathParameters['episode']) ??
          _episodeRef;
      final Object? extra = route.extra;
      _launch = extra is PlayerLaunch ? extra : null;
      _memory = ref.read(playerMemoryProvider).read(_episodeRef.anime);
      _fit = _memory.fit ?? BoxFit.contain;
      _speed = _memory.speed ?? _prefs.speed;
      _subtitleLanguage = _memory.subtitleOff
          ? null
          : _memory.subtitleLanguage;
      _endsTimer?.cancel();
      _endsTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _refreshEndTime(),
      );

      await _lifecycle.acquire(reason: 'episode');
      final Player? created = _playerInstance;
      if (_disposed || !mounted) {
        // The route was left while the engine was being created. It would
        // otherwise play invisibly: release the one that was just made.
        await _lifecycle.release(PlayerExitReason.routeReplaced);
        return;
      }
      if (created == null) return;
      _video = VideoController(created);
      _watchPip();
      _fatal = false;
      _listen();
      _setupAudio();
      _loadSaved();
      _loadEpisodes();
      _readLevels();
      _loadServers();

      _saveTimer?.cancel();
      _saveTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _saveProgress(),
      );
      _statsFlushTimer?.cancel();
      _statsFlushTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _flushWatchStats(),
      );
    } on Object {
      _fatal = true;
      _loading = false;
      _restoreSystemUi();
    }
    if (mounted) setState(() {});
  }

  /// Builds the media_kit player behind the lifecycle controller.
  PlayerAudioEngine _createEngine() {
    final Player created = Player();
    _playerInstance = created;
    return _MediaKitAudioEngine(created);
  }

  /// Wakelock and system chrome, restored whatever path left the player.
  Future<void> _releasePlatform() async {
    try {
      await WakelockPlus.disable();
    } on Object {
      // The wakelock is released with the process anyway.
    }
    _restoreSystemUi();
  }

  /// Watches the real PiP state. Leaving PiP back into the app keeps the
  /// player; a window closed with its own button while the app is away stops
  /// and disposes it.
  void _watchPip() {
    _pipWatch?.cancel();
    try {
      _pipWatch = Floating().pipStatusStream.listen((PiPStatus status) {
        final bool enabled = status == PiPStatus.enabled;
        if (enabled) {
          _pipEntered = true;
          unawaited(
            _lifecycle.pipStatus(enabled: true, appInForeground: _appForeground),
          );
          return;
        }
        if (!_pipEntered) return;
        _pipEntered = false;
        // The status flips before the app is resumed when the viewer taps the
        // window, so the verdict waits for the lifecycle to settle.
        Timer(const Duration(milliseconds: 700), () {
          if (!mounted || _appForeground) return;
          unawaited(
            _lifecycle.pipStatus(
              enabled: false,
              appInForeground: _appForeground,
            ),
          );
        });
      });
    } on Object {
      _pipWatch = null;
    }
  }

  /// Portrait and the normal system chrome, whatever path left the player.
  void _restoreSystemUi() {
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _lockTimer?.cancel();
    _stallTimer?.cancel();
    _failTimer?.cancel();
    _resumeTimer?.cancel();
    _sleepTimer?.cancel();
    _levelTimer?.cancel();
    _doubleTimer?.cancel();
    _introTimer?.cancel();
    _titleCardTimer?.cancel();
    _boostGesture?.dispose();
    _endsTimer?.cancel();
    _saveTimer?.cancel();
    _statsFlushTimer?.cancel();
    _flushWatchStats();
    for (final StreamSubscription<Object?> sub in _subscriptions) {
      sub.cancel();
    }
    _interruptions?.cancel();
    _noisy?.cancel();
    _pipWatch?.cancel();
    // After the position stream is cancelled, so no late tick touches a
    // disposed notifier.
    _positionNow.dispose();
    _playerInstance = null;
    // One owner tears the player down: save the position, stop, dispose and
    // release the wakelock. The chain outlives this widget, so the audio is
    // silent even when the route went away before the last frame.
    unawaited(
      _lifecycle
          .release(PlayerExitReason.popped)
          .then((void _) => _deleteAfterWatch()),
    );
    // A wedged platform call earlier in the release queue must never leave the
    // episode audible after the screen closed: if the player is still alive a
    // moment later, silence it directly.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 700))
          .then((void _) => _lifecycle.forceSilence()),
    );
    unawaited(_brightnessApi.resetApplicationScreenBrightness());
    // Restored here and again by the router guard, so an error, a replaced
    // route or a restored process can never leave the app in landscape.
    _restoreSystemUi();
    super.dispose();
  }

  /// Deletes the local copy once the episode was watched to its end, when
  /// the user asked for that in the download settings.
  Future<void> _deleteAfterWatch() async {
    if (_duration <= Duration.zero) return;
    if (_position.inMilliseconds / _duration.inMilliseconds < 0.9) return;
    final EpisodeRef episode = _episodeRef;
    try {
      final DownloadService service = await ref.read(
        downloadServiceProvider.future,
      );
      await service.onEpisodeWatched(episode);
    } on Object {
      // The download stays available for the next viewing.
    }
  }

  void _listen() {
    _subscriptions.addAll(<StreamSubscription<Object?>>[
      _player.stream.position.listen((Duration value) => _onPosition(value)),
      _player.stream.duration.listen((Duration value) => _onDuration(value)),
      _player.stream.playing.listen((bool value) => _onPlaying(value)),
      _player.stream.buffer.listen((Duration value) {
        if (mounted) setState(() => _buffer = value);
      }),
      _player.stream.error.listen((String value) => _onError(value)),
      _player.stream.completed.listen((bool value) {
        if (value) _onCompleted();
      }),
    ]);
  }

  Future<void> _setupAudio() async {
    try {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _interruptions = session.interruptionEventStream.listen((
        AudioInterruptionEvent event,
      ) {
        if (event.begin && event.type != AudioInterruptionType.duck) {
          unawaited(_lifecycle.pauseFor('audioFocusLost'));
        }
      });
      _noisy = session.becomingNoisyEventStream.listen((void _) {
        unawaited(_lifecycle.pauseFor('headphonesUnplugged'));
      });
    } on Object {
      // Audio focus stays with the platform defaults.
    }
  }

  Future<void> _readLevels() async {
    try {
      final double volume = await VolumeController.instance.getVolume();
      final double brightness = await _brightnessApi.application;
      if (!mounted) return;
      setState(() {
        _volume = volume;
        _brightness = brightness;
      });
    } on Object {
      // Keep the last known levels.
    }
  }

  void _loadSaved() {
    _saved = ref.read(watchProgressRepositoryProvider).progress(_episodeRef);
  }

  Future<void> _loadEpisodes() async {
    try {
      final List<Episode> episodes = await ref
          .read(animeRepositoryProvider)
          .episodes(_animeRef);
      if (!mounted) return;
      setState(() {
        _episodes = <Episode>[...episodes]
          ..sort((Episode a, Episode b) => a.number.compareTo(b.number));
      });
    } on AnimeFailure {
      // Playback still works without the episode list.
    }
  }

  // ------------------------------------------------------------- streaming

  Future<void> _loadServers({Duration? keep}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    // A finished download always plays first, with no network at all.
    try {
      final DownloadItem? offline = await ref.read(
        downloadedEpisodeProvider(_episodeRef).future,
      );
      final String? path = offline?.localPath;
      if (path != null) {
        setState(() {
          _servers = const <VideoServer>[];
          _candidates = const <_Candidate>[];
          _loading = false;
          _error = null;
        });
        try {
          _resetStreamHeaders();
          await _player.open(Media(path), play: true);
          await _player.setRate(_speed);
          if (keep != null && keep > const Duration(seconds: 2)) {
            await _player.seek(keep);
          }
          _armStall();
          return;
        } on Object {
          // A broken local file falls back to the network mirrors.
        }
      }
    } on Object {
      // Without a local file the player streams as usual.
    }

    try {
      final repository = ref.read(animeRepositoryProvider);
      final List<ResolvedServer> resolved = await repository.resolvedServers(
        _episodeRef,
      );
      List<VideoServer> servers = <VideoServer>[
        for (final ResolvedServer server in resolved) server.toVideoServer(),
      ];
      // A strict probe must never empty a working session: the raw mirrors
      // are the fallback when nothing answered the probe in time.
      if (servers.isEmpty) servers = await repository.servers(_episodeRef);
      if (!mounted) return;
      if (servers.isEmpty) {
        setState(() {
          _loading = false;
          _error = AppLocalizations.of(context).playbackFailed;
        });
        return;
      }

      setState(() => _servers = servers);

      final VideoServer first = servers.first;
      final List<VideoStream> ordered = _ordered(first);
      final int stream = _preferred(ordered);
      final List<_Candidate> candidates = _buildCandidates(0, stream);

      setState(() {
        _candidates = candidates;
        _candidate = 0;
        _loading = false;
        _switching = false;
        _error = null;
      });

      await _openCandidate(keep: keep);
    } on AnimeFailure {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).playbackFailed;
      });
    } on Object {
      // Anything unexpected still lands on the designed error state.
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).playbackFailed;
      });
    }
  }

  /// Highest first, one per distinct label: the panel never shows the same
  /// quality twice and never lists a server as a quality.
  List<VideoStream> _ordered(VideoServer server) =>
      PlayerQuality.ordered(server.streams);

  int _preferred(List<VideoStream> streams) {
    final int chosen = _matchPreferred(streams);
    // Data saver caps the start below 480p on top of the chosen quality; the
    // quality menu still offers every other rendition.
    if (ref.read(dataSaverActiveProvider)) {
      final int capped = streams.lastIndexWhere(
        (VideoStream item) => item.qualityRank > 0 && item.qualityRank <= 480,
      );
      if (capped >= 0 &&
          (chosen < 0 ||
              chosen >= streams.length ||
              streams[chosen].qualityRank > 480)) {
        return capped;
      }
    }
    return chosen;
  }

  /// Exact height, then the nearest lower, then the nearest available above.
  int _matchPreferred(List<VideoStream> streams) {
    final String? wanted = _prefs.quality;
    if (wanted == null) return 0;
    final int target = VideoStream.rankOf(wanted);
    if (target <= 0) {
      final int exact = streams.indexWhere(
        (VideoStream item) =>
            item.quality.toLowerCase() == wanted.toLowerCase(),
      );
      return exact < 0 ? 0 : exact;
    }
    int below = -1;
    int above = -1;
    for (int index = 0; index < streams.length; index++) {
      final int rank = streams[index].qualityRank;
      if (rank == target) return index;
      if (rank <= 0) continue;
      if (rank < target && (below < 0 || rank > streams[below].qualityRank)) {
        below = index;
      }
      if (rank > target && (above < 0 || rank < streams[above].qualityRank)) {
        above = index;
      }
    }
    if (below >= 0) return below;
    return above < 0 ? 0 : above;
  }

  List<_Candidate> _buildCandidates(int server, int stream) {
    final List<_Candidate> result = <_Candidate>[];
    for (
      int index = stream;
      index < _ordered(_servers[server]).length;
      index++
    ) {
      result.add(_Candidate(server, index));
    }
    for (int next = server + 1; next < _servers.length; next++) {
      for (int index = 0; index < _ordered(_servers[next]).length; index++) {
        result.add(_Candidate(next, index));
      }
    }
    return result;
  }

  /// The one state of playback: loading, buffering, playing, paused, ended or
  /// error. The chrome reads only this, so no two indicators overlap.
  _Phase get _phase {
    if (_error != null) return _Phase.error;
    if (_loading) return _Phase.loading;
    if (_switching) return _Phase.buffering;
    if (_duration > Duration.zero && _position >= _duration) {
      return _Phase.ended;
    }
    return _playing ? _Phase.playing : _Phase.paused;
  }

  VideoStream? get _currentStream {
    if (_servers.isEmpty) return null;
    final List<VideoStream> ordered = _ordered(_servers[_serverIndex]);
    if (ordered.isEmpty) return null;
    return ordered[_streamIndex.clamp(0, ordered.length - 1)];
  }

  Future<void> _openCandidate({Duration? keep}) async {
    if (_candidates.isEmpty) return;
    final _Candidate candidate = _candidates[_candidate];
    final VideoServer server = _servers[candidate.server];
    final List<VideoStream> ordered = _ordered(server);
    if (ordered.isEmpty) return;

    final int index = candidate.stream.clamp(0, ordered.length - 1);
    final VideoStream stream = ordered[index];
    final bool wasPlaying = _playing;

    setState(() {
      _serverIndex = candidate.server;
      _streamIndex = index;
      _ready = false;
      _switching = false;
    });

    try {
      _applyStreamHeaders(stream);
      // The new media opens paused: the saved position is restored first and
      // playback resumes only when it was running before the switch.
      await _player.open(
        Media(stream.url, httpHeaders: stream.headers),
        play: false,
      );
      await _player.setRate(_speed);
      if (keep != null && keep > Duration.zero) {
        await _waitForDuration();
        await _player.seek(keep);
      }
      _restoreSubtitle(stream);
      if (wasPlaying) await _player.play();
    } on Object {
      // A stream the native player cannot open moves to the next candidate.
      if (mounted) unawaited(_failover());
      return;
    }
    _armStall();
  }

  void _armStall() {
    _stallTimer?.cancel();
    _stallTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted) return;
      if (!_playing && _position < const Duration(seconds: 5)) {
        _failover();
      }
    });
  }

  Future<void> _failover() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (_switching || _candidates.isEmpty) return;

    if (_candidate + 1 < _candidates.length) {
      _switching = true;
      final int previous = _candidates[_candidate].server;
      _candidate++;
      if (_candidates[_candidate].server != previous) {
        _failedServers.add(previous);
      }
      _showFail(l10n.switchingServer);
      await _openCandidate(
        keep: _position > const Duration(seconds: 2) ? _position : null,
      );
      return;
    }

    // Every mirror of this pass failed. Signed links expire, so the episode is
    // resolved once more before the error state is shown.
    if (!_refreshedStreams) {
      _refreshedStreams = true;
      _switching = true;
      _showFail(l10n.switchingServer);
      final Duration keep = _position > const Duration(seconds: 2)
          ? _position
          : Duration.zero;
      try {
        final List<ResolvedServer> resolved = await ref
            .read(animeRepositoryProvider)
            .resolvedServers(_episodeRef, refresh: true);
        if (!mounted) return;
        if (resolved.isNotEmpty) {
          final List<VideoServer> servers = <VideoServer>[
            for (final ResolvedServer server in resolved)
              server.toVideoServer(),
          ];
          final List<VideoStream> ordered = _ordered(servers.first);
          setState(() {
            _servers = servers;
            _failedServers.clear();
            _candidates = _buildCandidates(0, _preferred(ordered));
            _candidate = 0;
          });
          await _openCandidate(keep: keep);
          return;
        }
      } on Object {
        // Nothing answered the fresh pass; the fallback paths stay in place.
      }
      if (!mounted) return;
    }

    if (!_software) {
      _software = true;
      _switching = true;
      _showFail(l10n.switchingServer);
      final Duration keep = _position > const Duration(seconds: 2)
          ? _position
          : Duration.zero;
      await _player.stop();
      if (!mounted) return;
      setState(() {
        _video = VideoController(
          _player,
          configuration: const VideoControllerConfiguration(
            enableHardwareAcceleration: false,
          ),
        );
      });
      _candidate = 0;
      await _openCandidate(keep: keep);
      return;
    }

    setState(() {
      _error = l10n.playbackFailed;
      _switching = false;
    });
  }

  void _onError(String message) {
    if (!mounted || _error != null) return;
    // The stream and nothing else: the address never reaches the log.
    DiagnosticsLog.instance.event('playback', 'stream error');
    _failover();
  }

  /// Sets the headers mpv sends for the manifest and for every request it
  /// derives from it: segments, keys and subtitle files.
  void _applyStreamHeaders(VideoStream stream) {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final List<String> fields = <String>[];
    String? userAgent;
    String? referer;
    for (final MapEntry<String, String> entry in stream.headers.entries) {
      switch (entry.key.toLowerCase()) {
        case 'user-agent':
          userAgent = entry.value;
        case 'referer':
        case 'referrer':
          referer = entry.value;
        default:
          fields.add('${entry.key}: ${entry.value}');
      }
    }
    platform.setProperty('http-header-fields', fields.join(','));
    platform.setProperty('user-agent', userAgent ?? kSourceUserAgent);
    platform.setProperty('referrer', referer ?? '');
  }

  /// A local file needs none of the network headers the last stream set.
  void _resetStreamHeaders() {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    platform.setProperty('http-header-fields', '');
    platform.setProperty('user-agent', kSourceUserAgent);
    platform.setProperty('referrer', '');
  }

  /// Waits for the new media to report a duration so a seek lands.
  Future<void> _waitForDuration() async {
    try {
      await _player.stream.duration
          .firstWhere((Duration value) => value > Duration.zero)
          .timeout(const Duration(seconds: 6));
    } on Object {
      // The seek is still attempted; the saved position is kept either way.
    }
  }

  /// Re-applies the selected subtitle on the switch when the new stream
  /// publishes the same language.
  void _restoreSubtitle(VideoStream stream) {
    final String? language = _subtitleLanguage;
    if (language == null) return;
    for (final VideoSubtitle subtitle in stream.subtitles) {
      if (subtitle.language == language) {
        _setSubtitle(subtitle);
        return;
      }
    }
    // The new stream publishes no track in that language.
    _subtitleLanguage = null;
  }

  void _onPosition(Duration value) {
    if (!mounted) return;
    _position = value;
    // The timeline repaints itself; the rest of the screen stays untouched.
    _positionNow.value = value;
    if (_introShownAt != null && value >= const Duration(minutes: 3)) {
      _introTimer?.cancel();
      setState(() => _introShownAt = null);
    }
    if (!_ready && value > const Duration(seconds: 1)) {
      setState(() => _ready = true);
      _armStall();
    }
    // The title card belongs to a fresh start: a viewer resuming a minute in
    // never sees it.
    if (shouldShowTitleCard(
      enabled: _prefs.titleCard,
      isMovie: _isMovie,
      shown: _titleCardDone,
      position: value,
    )) {
      _showTitleCard();
    }
  }

  void _showTitleCard() {
    _titleCardDone = true;
    _titleCardTimer?.cancel();
    setState(() => _titleCardShown = true);
    _titleCardTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _titleCardShown = false);
    });
  }

  void _onDuration(Duration value) {
    if (!mounted) return;
    setState(() => _duration = value);
    _refreshEndTime();
    if (_resumeHandled) return;
    _resumeHandled = true;
    _applyResume();
  }

  void _applyResume() {
    final WatchProgress? saved = _saved;
    if (saved == null || !_prefs.resume) return;
    final Duration target = Duration(milliseconds: saved.positionMs);
    if (target < const Duration(seconds: 10)) return;
    if (_duration > Duration.zero &&
        target.inMilliseconds > _duration.inMilliseconds * 0.9) {
      return;
    }

    _player.seek(target);
    setState(() {
      _resumePill = true;
      _resumeTarget = target;
    });
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _resumePill = false);
    });
  }

  void _onPlaying(bool value) {
    if (!mounted) return;
    setState(() => _playing = value);
    if (value) {
      _stallTimer?.cancel();
      WakelockPlus.enable();
      _markLibrary();
      _startOverlayTimer();
      _statsTick = DateTime.now();
      _statsCounting = true;
    } else {
      _flushWatchStats();
      _statsCounting = false;
      _statsTick = null;
      WakelockPlus.disable();
      _saveProgress();
    }
  }

  void _markLibrary() {
    if (_libraryMarked) return;
    final PlayerLaunch? launch = _launch;
    if (launch == null) return;
    _libraryMarked = true;
    unawaited(ref.read(libraryRepositoryProvider).markWatching(launch.anime));
  }

  void _onCompleted() {
    final AppLocalizations l10n = AppLocalizations.of(context);
    unawaited(_saveProgress(force: true));
    if (_sleepAtEnd) {
      setState(() {
        _sleep = null;
        _sleepAtEnd = false;
      });
      _player.pause();
      return;
    }

    final Episode? next = _nextEpisode();
    if (next == null) {
      _player.pause();
      return;
    }
    if (_prefs.autoPlayNext) {
      unawaited(_switchEpisode(next));
    } else {
      _player.pause();
      _position = _duration;
      _positionNow.value = _duration;
      if (mounted) _showFail(l10n.nextEpisodeTitle);
    }
  }

  /// A calm, dismissible failure page instead of the global error mark.
  Widget _fatalView(AppLocalizations l10n) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  PhosphorIconsRegular.warningCircle,
                  size: 44,
                  color: Colors.white70,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.playerFailedTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.playerFailedBody,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white60, height: 1.6),
                ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.latest);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        minimumSize: const Size(0, 44),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadii.pillShape,
                        ),
                      ),
                      child: Text(l10n.backLabel),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: () {
                        setState(() {
                          _fatal = false;
                          _loading = true;
                        });
                        unawaited(_start());
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppRadii.pillShape,
                        ),
                      ),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- episodes

  Episode? _nextEpisode() {
    if (_episodes.isEmpty) return null;
    final int index = _episodes.indexWhere(
      (Episode episode) => episode.ref == _episodeRef,
    );
    if (index < 0 || index + 1 >= _episodes.length) return null;
    return _episodes[index + 1];
  }

  Episode? _previousEpisode() {
    if (_episodes.isEmpty) return null;
    final int index = _episodes.indexWhere(
      (Episode episode) => episode.ref == _episodeRef,
    );
    if (index <= 0) return null;
    return _episodes[index - 1];
  }

  Future<void> _switchEpisode(Episode episode) async {
    _flushWatchStats();
    _statsCounting = false;
    _statsTick = null;
    await _saveProgress(force: true);
    _stallTimer?.cancel();
    _resumePill = false;
    _resumeHandled = false;
    _saved = ref.read(watchProgressRepositoryProvider).progress(episode.ref);
    _watchedMarked = false;
    _titleCardDone = false;
    _titleCardShown = false;
    _titleCardTimer?.cancel();
    _introUsed = false;
    _introShownAt = null;
    _introTimer?.cancel();
    _positionNow.value = Duration.zero;
    setState(() {
      _episodeRef = episode.ref;
      _position = Duration.zero;
      _duration = Duration.zero;
      _buffer = Duration.zero;
    });
    await _loadServers();
    HapticFeedback.selectionClick();
  }

  // -------------------------------------------------------------- progress

  void _flushWatchStats() {
    if (!_statsCounting || _statsTick == null) return;
    final DateTime now = DateTime.now();
    final int seconds = now.difference(_statsTick!).inSeconds;
    _statsTick = now;
    if (seconds <= 0) return;
    final AnimeSummary? anime = _animeSummary;
    if (anime == null) return;
    unawaited(
      ref
          .read(watchStatsRepositoryProvider)
          .recordSeconds(
            at: now,
            seconds: seconds,
            animeRef: _animeRef,
            title: anime.title,
            coverUrl: anime.coverUrl,
            genres: anime.genres,
          ),
    );
  }

  Future<void> _saveProgress({bool force = false}) async {
    if (_duration == Duration.zero) {
      if (_position < const Duration(seconds: 2)) return;
    }
    if (_position < const Duration(seconds: 2)) return;

    final int number = _episodeNumber;
    final bool watched =
        _duration > Duration.zero &&
        _position.inMilliseconds >= _duration.inMilliseconds * 0.5;

    final Episode? next = _nextEpisode();
    await ref
        .read(watchProgressRepositoryProvider)
        .save(
          WatchProgress(
            animeRef: _animeRef,
            episodeRef: _episodeRef,
            episodeNumber: number,
            positionMs: _position.inMilliseconds,
            durationMs: _duration.inMilliseconds,
            isWatched: watched,
            updatedAt: DateTime.now(),
            animeTitle: _launch?.anime.title ?? '',
            coverUrl: _launch?.anime.coverUrl ?? '',
            animeType: _launch?.anime.type ?? AnimeType.unknown,
            nextEpisodeRef: next?.ref,
            nextEpisodeNumber: next?.number,
          ),
        );

    if (watched && !_watchedMarked) {
      _watchedMarked = true;
      await ref.read(watchProgressRepositoryProvider).markWatched(_episodeRef);
      unawaited(
        ref.read(watchStatsRepositoryProvider).markEpisodeWatched(
              _episodeRef.opaque,
              day: DateTime.now(),
            ),
      );
    }

    if (force) {
      // The save is already durable in the box.
    }
  }

  // -------------------------------------------------------------- lifecycle

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_inPip && _playing) {
        // PiP playback keeps counting.
      } else {
        _flushWatchStats();
        _statsCounting = false;
        _statsTick = null;
      }
      _saveProgress();
      // Outside PiP the audio never continues in the background: it pauses at
      // once, and it pauses when PiP was requested but never came up.
      unawaited(_pauseInBackground());
    }
    if (state == AppLifecycleState.inactive && _playing && _prefs.autoPip) {
      unawaited(_autoEnterPip());
    }
    if (state == AppLifecycleState.resumed) {
      _inPip = false;
      _pipEntered = false;
      unawaited(_lifecycle.appForegrounded());
      if (_playing) {
        _statsTick = DateTime.now();
        _statsCounting = true;
      }
      WakelockPlus.enable();
    }
    if (state == AppLifecycleState.detached) {
      unawaited(_lifecycle.release(PlayerExitReason.processDetached));
    }
  }

  Future<void> _pauseInBackground() async {
    bool inPip = false;
    if (_inPip) inPip = await _pipConfirmed();
    await _lifecycle.appBackgrounded(inPip: inPip && _playing);
  }

  /// The platform's own answer, polled for a moment because the small window
  /// takes a beat to appear after it is requested.
  Future<bool> _pipConfirmed() async {
    try {
      final Floating floating = Floating();
      for (int attempt = 0; attempt < 5; attempt++) {
        if (await floating.pipStatus == PiPStatus.enabled) return true;
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } on Object {
      return false;
    }
    return false;
  }

  /// Requests PiP for the automatic path; the flag only says a window is
  /// really showing once the platform confirms it.
  Future<void> _autoEnterPip() async {
    _inPip = true;
    try {
      final Floating floating = Floating();
      if (!await floating.isPipAvailable) {
        _inPip = false;
        return;
      }
      await floating.enable(const ImmediatePiP());
      _pipEntered = true;
    } on Object {
      _inPip = false;
      _pipEntered = false;
    }
  }

  // ------------------------------------------------------------------- PiP

  Future<void> _enterPip() async {
    try {
      final Floating floating = Floating();
      if (!await floating.isPipAvailable) return;
      _inPip = true;
      await floating.enable(const ImmediatePiP());
      _pipEntered = true;
    } on Object {
      // The device does not support PiP.
      _inPip = false;
    }
    if (mounted) setState(() {});
  }

  // --------------------------------------------------------------- overlay

  void _startOverlayTimer() {
    _hideTimer?.cancel();
    if (!_overlay || !_playing || _locked || _panel != _Panel.none) return;
    _hideTimer = Timer(_hideDelay, () {
      if (mounted) setState(() => _overlay = false);
    });
    _armIntro();
  }

  void _toggleOverlay() {
    if (_locked) {
      _showLockHint();
      return;
    }
    if (_panel != _Panel.none) {
      setState(() => _panel = _Panel.none);
      return;
    }
    setState(() => _overlay = !_overlay);
    _startOverlayTimer();
  }

  void _showLockHint() {
    _lockTimer?.cancel();
    setState(() => _lockHint = true);
    _lockTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lockHint = false);
    });
  }

  void _toast(String message) => _showFail(message);

  void _showFail(String message) {
    if (!mounted) return;
    _failTimer?.cancel();
    setState(() => _failPill = message);
    _failTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _failPill = null);
    });
  }

  void _showLevel({
    required bool right,
    required IconData icon,
    required double value,
  }) {
    if (!mounted) return;
    _levelTimer?.cancel();
    setState(() {
      _levelShown = true;
      _levelRight = right;
      _levelIcon = icon;
      _levelValue = value.clamp(0.0, 1.0);
    });
    _levelTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _levelShown = false);
    });
  }

  void _togglePlay() {
    HapticFeedback.selectionClick();
    if (_phase == _Phase.ended) {
      // The episode finished: the same button starts it again.
      _seekTo(Duration.zero);
      _player.play();
    } else if (_playing) {
      _player.pause();
    } else {
      _player.play();
    }
    _refreshEndTime();
    _startOverlayTimer();
  }

  void _seekBy(int seconds) {
    if (_duration == Duration.zero) return;
    Duration target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > _duration) target = _duration;
    _player.seek(target);
    _position = target;
    _positionNow.value = target;
    setState(() => _resumePill = false);
    _refreshEndTime();
  }

  void _seekTo(Duration target) {
    if (_duration == Duration.zero) return;
    final Duration clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    _player.seek(clamped);
    _position = clamped;
    _positionNow.value = clamped;
    setState(() => _resumePill = false);
  }

  void _skipIntro() {
    final Duration target = Duration(seconds: 85);
    _seekTo(
      _duration > Duration.zero && target > _duration ? _duration : target,
    );
    _introTimer?.cancel();
    setState(() {
      _introUsed = true;
      _introShownAt = null;
    });
  }

  /// Shows the pill for eight seconds each time the controls bring it back,
  /// while the episode is still inside [skipIntroWindow].
  void _armIntro() {
    _introTimer?.cancel();
    if (!shouldOfferSkipIntro(
      enabled: _prefs.skipIntro,
      isMovie: _isMovie,
      used: _introUsed,
      position: _position,
    )) {
      return;
    }
    setState(() => _introShownAt = DateTime.now());
    _introTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _introShownAt = null);
    });
  }

  /// The download of this episode, live from the downloader's own stream.
  DownloadItem? get _downloadItem {
    final List<DownloadItem> items =
        ref.watch(downloadItemsProvider).asData?.value ??
        const <DownloadItem>[];
    for (final DownloadItem item in items) {
      if (item.episodeRef == _episodeRef) return item;
    }
    return null;
  }

  /// The button in the top toolbar: download, then pause or cancel.
  Future<void> _onDownloadTap(DownloadItem? item) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (item == null) {
      final Episode? episode = _currentEpisode;
      final AnimeSummary? anime = _animeSummary;
      if (episode == null || anime == null) {
        AppToast.warning(context, l10n.downloadStartFailed);
        return;
      }
      await showDownloadOptionsSheet(
        context,
        anime: anime,
        episodes: <Episode>[episode],
      );
      return;
    }

    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DownloadService service = await ref.read(
      downloadServiceProvider.future,
    );
    if (!mounted) return;
    final String? choice = await AppSheets.show<String>(
      context,
      title: _isMovie
          ? l10n.typeMovie
          : l10n.downloadEpisodeLine(item.episodeNumber, item.quality),
      subtitle: item.anime.title,
      children: <Widget>[
        if (item.status == DownloadStatus.paused)
          ListTile(
            leading: const Icon(PhosphorIconsRegular.play, size: 20),
            title: Text(l10n.downloadResume),
            onTap: () => Navigator.of(context).pop('resume'),
          )
        else if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing ||
            item.status == DownloadStatus.queued)
          ListTile(
            leading: const Icon(PhosphorIconsRegular.pause, size: 20),
            title: Text(l10n.downloadPause),
            onTap: () => Navigator.of(context).pop('pause'),
          ),
        if (item.status == DownloadStatus.completed)
          ListTile(
            leading: const Icon(PhosphorIconsRegular.playCircle, size: 20),
            title: Text(l10n.downloadOfflineReady),
            onTap: () => Navigator.of(context).pop('ready'),
          ),
        ListTile(
          leading: Icon(
            PhosphorIconsRegular.trash,
            size: 20,
            color: scheme.error,
          ),
          title: Text(
            l10n.downloadCancel,
            style: TextStyle(color: scheme.error),
          ),
          onTap: () => Navigator.of(context).pop('cancel'),
        ),
      ],
    );
    switch (choice) {
      case 'resume':
        await service.resume(item.id);
      case 'pause':
        await service.pause(item.id);
      case 'cancel':
        await service.cancel(item.id);
      case 'ready':
        if (mounted) {
          AppToast.success(context, l10n.downloadOfflineReady);
        }
    }
  }

  /// The anime behind this episode, for the downloader.
  AnimeSummary? get _animeSummary {
    final PlayerLaunch? launch = _launch;
    if (launch != null) return launch.anime;
    return ref.watch(animeDetailsProvider(_animeRef)).asData?.value.summary;
  }

  /// Whether the skip-intro pill is on screen right now. It never shows over a
  /// stream that has not started: only the real first ten seconds count.
  bool get _skipIntroVisible =>
      _ready &&
      _introShownAt != null &&
      shouldOfferSkipIntro(
        enabled: _prefs.skipIntro,
        isMovie: _isMovie,
        used: _introUsed,
        position: _position,
      );

  void _setSpeed(double speed) {
    _player.setRate(speed);
    setState(() => _speed = speed);
    _memory = _memory.withSpeed(speed);
    unawaited(ref.read(playerMemoryProvider).write(_animeRef, _memory));
    _refreshEndTime();
    _startOverlayTimer();
  }

  /// When the episode ends at the current speed, in the device's own clock
  /// format. Computed on a seek, a speed change or a pause — never per frame.
  void _refreshEndTime() {
    if (!mounted) return;
    final DateTime? next = playerEndTime(
      now: DateTime.now(),
      position: _position,
      duration: _duration,
      speed: _speed,
      playing: _playing,
    );
    final bool samePresence = (_endsAt == null) == (next == null);
    if (samePresence && _endsAt?.minute == next?.minute) return;
    setState(() => _endsAt = next);
  }

  String _clockLabel(DateTime at) =>
      MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(at),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );

  /// Locks the landscape side that is in use, and unlocks back to sensor
  /// landscape. The portrait restore on every exit path stays in charge.
  Future<void> _toggleRotationLock() async {
    HapticFeedback.selectionClick();
    if (_rotationLocked) {
      setState(() => _rotationLocked = false);
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      return;
    }
    final int? rotation = await DeviceStatus.displayRotation();
    final DeviceOrientation side = DeviceStatus.landscapeOf(rotation ?? 3);
    if (!mounted) return;
    setState(() => _rotationLocked = true);
    await SystemChrome.setPreferredOrientations(<DeviceOrientation>[side]);
    _startOverlayTimer();
  }

  /// Puts this anime back on the defaults and forgets its memory.
  Future<void> _resetMemory() async {
    await ref.read(playerMemoryProvider).clear(_animeRef);
    if (!mounted) return;
    setState(() {
      _memory = const PlayerMemory();
      _fit = BoxFit.contain;
      _speed = _prefs.speed;
      _subtitleLanguage = null;
    });
    unawaited(_player.setRate(_speed));
    unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
    _refreshEndTime();
    _toast(AppLocalizations.of(context).playerMemoryResetDone);
  }

  void _cycleFit() {
    setState(() {
      _fit = switch (_fit) {
        BoxFit.contain => BoxFit.cover,
        BoxFit.cover => BoxFit.fill,
        _ => BoxFit.contain,
      };
    });
    _memory = _memory.withFit(_fit);
    unawaited(ref.read(playerMemoryProvider).write(_animeRef, _memory));
    HapticFeedback.selectionClick();
    final AppLocalizations l10n = AppLocalizations.of(context);
    _showFail(switch (_fit) {
      BoxFit.cover => l10n.fitCover,
      BoxFit.fill => l10n.fitStretch,
      _ => l10n.fitContain,
    });
    _startOverlayTimer();
  }

  void _toggleLock() {
    HapticFeedback.selectionClick();
    setState(() {
      _locked = !_locked;
      _overlay = !_locked;
      _panel = _Panel.none;
      _lockHint = false;
    });
    _startOverlayTimer();
  }

  void _setSleep(Duration? value) {
    _sleepTimer?.cancel();
    _sleepAtEnd = false;
    if (value == null) {
      setState(() => _sleep = null);
      return;
    }
    if (value == Duration.zero) {
      setState(() {
        _sleep = Duration.zero;
        _sleepAtEnd = true;
      });
      return;
    }
    setState(() => _sleep = value);
    _sleepTimer = Timer(value, () {
      if (mounted) {
        _player.pause();
        setState(() => _sleep = null);
      }
    });
  }

  // --------------------------------------------------------------- gestures

  void _onDoubleTapDown(TapDownDetails details) {
    if (_locked || !_prefs.gestures) return;
    final double width = MediaQuery.sizeOf(context).width;
    _doubleSide = details.localPosition.dx < width / 2 ? -1 : 1;
  }

  void _onDoubleTap() {
    if (_locked || !_prefs.gestures) return;
    final int seconds = _prefs.seekSeconds * _doubleSide;
    _doubleTimer?.cancel();
    _doubleTotal += seconds.abs() * _doubleSide.sign;
    if (_doubleTotal.sign != _doubleSide.sign) {
      _doubleTotal = seconds;
    }
    _seekBy(_doubleSide * _prefs.seekSeconds);
    HapticFeedback.lightImpact();
    setState(() {});
    _toast('${_doubleSide > 0 ? '+' : '−'}${_doubleTotal.abs()}');
    _doubleTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() => _doubleTotal = 0);
      }
    });
  }

  void _onVerticalStart(DragStartDetails details) {
    if (_locked || !_prefs.gestures || _boosting) return;
    _drag = Axis.vertical;
    _dragStart = details.localPosition;
    final double width = MediaQuery.sizeOf(context).width;
    _levelRight = details.localPosition.dx > width / 2;
  }

  void _onVerticalUpdate(DragUpdateDetails details) {
    if (_drag != Axis.vertical) return;
    final double height = MediaQuery.sizeOf(context).height;
    final double delta =
        (_dragStart.dy - details.localPosition.dy) / (height * 0.7);
    if (_levelRight) {
      final double value = (_volume + delta).clamp(0.0, 1.0);
      _volume = value;
      unawaited(VolumeController.instance.setVolume(value));
      _showLevel(
        right: true,
        icon: value == 0
            ? PhosphorIconsRegular.speakerSlash
            : (value < 0.5
                  ? PhosphorIconsRegular.speakerLow
                  : PhosphorIconsRegular.speakerHigh),
        value: value,
      );
    } else {
      final double value = (_brightness + delta).clamp(0.02, 1.0);
      _brightness = value;
      unawaited(_brightnessApi.setApplicationScreenBrightness(value));
      _showLevel(right: false, icon: PhosphorIconsRegular.sun, value: value);
    }
  }

  void _onVerticalEnd(DragEndDetails details) {
    if (_drag == Axis.vertical) _drag = null;
  }

  void _onHorizontalStart(DragStartDetails details) {
    if (_locked || !_prefs.gestures) return;
    _drag = Axis.horizontal;
    _dragStart = details.localPosition;
    _dragStartPosition = _position;
  }

  void _onHorizontalUpdate(DragUpdateDetails details) {
    if (_drag != Axis.horizontal || _duration == Duration.zero) return;
    final double width = MediaQuery.sizeOf(context).width;
    final double delta = (details.localPosition.dx - _dragStart.dx) / width;
    final Duration target =
        _dragStartPosition +
        Duration(milliseconds: (delta * _duration.inMilliseconds).round());
    setState(() {
      _seekPreview = target < Duration.zero
          ? Duration.zero
          : (target > _duration ? _duration : target);
    });
  }

  void _onHorizontalEnd(DragEndDetails details) {
    if (_drag != Axis.horizontal) return;
    _drag = null;
    final Duration? target = _seekPreview;
    setState(() => _seekPreview = null);
    if (target != null) _seekTo(target);
  }

  void _onLongPress() {
    if (_locked || !_prefs.gestures) return;
    _boostFrom = _speed;
    _boostMultiple = 2;
    _boosting = true;
    HapticFeedback.lightImpact();
    _boostGesture?.dispose();
    _boostGesture = BoostGesture(
      onChanged: (BoostSpeed speed) {
        if (!mounted) return;
        if (speed == BoostSpeed.none) return;
        setState(() => _boostMultiple = speed == BoostSpeed.triple ? 3 : 2);
        unawaited(_player.setRate(_boostFrom * _boostMultiple));
      },
    )..start();
    unawaited(_player.setRate(_boostFrom * 2));
    setState(() {});
  }

  /// Dragging while holding up goes to 3×, dragging back down returns to 2×.
  void _onLongPressMove(LongPressMoveUpdateDetails details) {
    if (!_boosting) return;
    _boostGesture?.drag(details.offsetFromOrigin.dy);
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_boosting) return;
    _boostGesture?.end();
    _boostGesture?.dispose();
    _boostGesture = null;
    _boosting = false;
    unawaited(_player.setRate(_boostFrom));
    setState(() {});
  }

  void _onScaleStart(ScaleStartDetails details) {
    if (_locked || !_prefs.gestures) return;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_locked || !_prefs.gestures) return;
    if (details.pointerCount < 2) return;
    if (details.scale > 1.15 && _fit != BoxFit.cover) {
      setState(() => _fit = BoxFit.cover);
    } else if (details.scale < 0.85 && _fit != BoxFit.contain) {
      setState(() => _fit = BoxFit.contain);
    }
  }

  // ------------------------------------------------------------------- exit

  Future<void> _leave() async {
    // Silence first: the position write can take a moment, and the episode
    // must not stay audible while the screen is closing.
    unawaited(_lifecycle.pauseFor('exit'));
    await _saveProgress(force: true);
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.latest);
    }
  }

  // ------------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerPreferences prefs = ref.watch(playerPreferencesProvider);

    final VideoController? video = _video;
    if (_fatal || video == null) return _fatalView(l10n);

    final String title =
        _launch?.anime.title ??
        ref
            .watch(animeDetailsProvider(_animeRef))
            .asData
            ?.value
            .summary
            .title ??
        '';
    final int number = _episodeNumber;
    final Episode? next = _nextEpisode();

    return PopScope(
      canPop: !_locked && _panel == _Panel.none,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        _restoreSystemUi();
        if (didPop) return;
        if (_locked) {
          _showLockHint();
        } else if (_panel != _Panel.none) {
          setState(() => _panel = _Panel.none);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Video(
              controller: video,
              fit: _fit,
              fill: Colors.black,
              controls: (VideoState state) => const SizedBox.shrink(),
              subtitleViewConfiguration: SubtitleViewConfiguration(
                style: TextStyle(
                  fontSize: prefs.subtitleFontSize,
                  color: Color(prefs.subtitleColor),
                  height: 1.35,
                  backgroundColor: Colors.black.withValues(
                    alpha: prefs.subtitleBackdropAlpha,
                  ),
                ),
              ),
            ),
            _gestureLayer(),
            // A warm wash above the picture, below every control: one plain
            // rectangle, no filter and no save layer.
            if (prefs.nightFilter > 0)
              IgnorePointer(
                child: AnimatedContainer(
                  duration: motionDuration(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  curve: AppCurves.standard,
                  color: nightFilterColor(prefs.nightFilter),
                ),
              ),
            if (_error != null) _errorView(l10n),
            // The chrome is part of the same stack as the picture: it is there
            // while loading too, so back and the tools never disappear.
            if (_error == null)
              _overlayView(
                l10n: l10n,
                title: title,
                number: number,
                next: next,
                prefs: prefs,
              ),
            if (_error == null && !_isMovie)
              _titleCard(l10n, title, number),
            if (_locked && _lockHint)
              Center(
                child: _RoundIcon(
                  icon: PhosphorIconsRegular.lockSimple,
                  size: 40,
                  onPressed: _toggleLock,
                  tooltip: l10n.unlockTooltip,
                ),
              ),
            if (_failPill != null) _pill(_failPill!),
            if (_boosting) _boostBadge(),
            if (_levelShown) _levelIndicator(),
            if (_seekPreview != null) _seekPreviewView(l10n),
            if (_resumePill && _resumeTarget != null)
              _resumeView(_resumeTarget!, l10n),
            if (_panel == _Panel.settings) _settingsPanel(l10n),
            if (_panel == _Panel.episodes) _episodesPanel(l10n),
          ],
        ),
      ),
    );
  }

  Widget _gestureLayer() {
    return Positioned.fill(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleOverlay,
          onDoubleTapDown: _onDoubleTapDown,
          onDoubleTap: _onDoubleTap,
          onLongPress: _onLongPress,
          onLongPressMoveUpdate: _onLongPressMove,
          onLongPressEnd: _onLongPressEnd,
          onVerticalDragStart: _onVerticalStart,
          onVerticalDragUpdate: _onVerticalUpdate,
          onVerticalDragEnd: _onVerticalEnd,
          onHorizontalDragStart: _onHorizontalStart,
          onHorizontalDragUpdate: _onHorizontalUpdate,
          onHorizontalDragEnd: _onHorizontalEnd,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
        ),
      ),
    );
  }

  Widget _errorView(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);

    return Stack(
      children: [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsRegular.warningCircle,
                size: 44,
                color: Colors.white.withValues(alpha: 0.8),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () {
                  _software = false;
                  _candidate = 0;
                  setState(() => _error = null);
                  _loadServers();
                },
                style: FilledButton.styleFrom(
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: _RoundIcon(
                icon: PhosphorIconsRegular.arrowLeft,
                onPressed: _leave,
                tooltip: l10n.backLabel,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _overlayView({
    required AppLocalizations l10n,
    required String title,
    required int number,
    required Episode? next,
    required PlayerPreferences prefs,
  }) {
    final bool show = _overlay && !_locked;

    return AnimatedOpacity(
      opacity: show ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      curve: AppCurves.standard,
      child: IgnorePointer(
        ignoring: !show,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _Scrim(alignment: Alignment.topCenter),
            const _Scrim(alignment: Alignment.bottomCenter),
            // The transport reads left to right in both languages, so no
            // arrow ever flips; the Arabic title keeps its own direction.
            SafeArea(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  children: <Widget>[
                    _topBar(
                      l10n: l10n,
                      title: title,
                      number: number,
                      active: show && !_inPip,
                    ),
                    Expanded(
                      child: Center(
                        child: _transportRow(
                          l10n: l10n,
                          prefs: prefs,
                          next: next,
                        ),
                      ),
                    ),
                    _bottomBar(l10n, prefs),
                  ],
                ),
              ),
            ),
            // It fades in with the controls, eight seconds at a time, and
            // never past the first three minutes or after it was used.
            // Both cards sit above the bottom controls: nothing covers the
            // seek bar or the tool row on any screen.
            Positioned(
              right: AppSpacing.lg,
              bottom: 148,
              child: IgnorePointer(
                ignoring: !_skipIntroVisible,
                child: AnimatedOpacity(
                  opacity: _skipIntroVisible ? 1 : 0,
                  duration: AppDurations.normal,
                  curve: AppCurves.standard,
                  child: _skipIntroButton(l10n),
                ),
              ),
            ),
            if (next != null)
              Positioned(
                right: AppSpacing.lg,
                bottom: 148,
                child: ValueListenableBuilder<Duration>(
                  valueListenable: _positionNow,
                  builder:
                      (BuildContext context, Duration position, Widget? _) {
                        final int left = (_duration - position).inSeconds;
                        if (left < 0 ||
                            left > 30 ||
                            _nextDismissedRefs.contains(_episodeRef.opaque)) {
                          return const SizedBox.shrink();
                        }
                        return _nextCard(l10n, next, left, prefs);
                      },
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The top bar: back, the title and its episode, then the three tools, then
  /// the clock and the battery. Every target is 48dp, so nothing overlaps.
  Widget _topBar({
    required AppLocalizations l10n,
    required String title,
    required int number,
    required bool active,
  }) {
    final ThemeData theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xxs,
        AppSpacing.xxs,
        AppSpacing.sm,
        AppSpacing.xxs,
      ),
      child: Row(
        children: <Widget>[
          _RoundIcon(
            icon: PhosphorIconsRegular.arrowLeft,
            onPressed: _leave,
            tooltip: l10n.backLabel,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (number > 0 && !_isMovie)
                    Text(
                      l10n.episodeBadge(number),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          // The top carries the quiet tools and the status, the bottom the
          // playback tools, so no row is crowded.
          _RoundIcon(
            icon: PhosphorIconsRegular.closedCaptioning,
            onPressed: _openSettingsPanel,
            tooltip: l10n.subtitlesTitle,
          ),
          _downloadButton(l10n),
          _RoundIcon(
            icon: PhosphorIconsRegular.gearSix,
            onPressed: _openSettingsPanel,
            tooltip: l10n.settingsTooltip,
          ),
          const SizedBox(width: AppSpacing.xs),
          PlayerStatusClock(active: active),
        ],
      ),
    );
  }

  /// The centre: previous, ten seconds back, play, ten seconds on, next.
  Widget _transportRow({
    required AppLocalizations l10n,
    required PlayerPreferences prefs,
    required Episode? next,
  }) {
    final Episode? previous = _previousEpisode();

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _centerButton(
          icon: PhosphorIconsRegular.skipBack,
          size: 28,
          tooltip: l10n.previousEpisode,
          enabled: previous != null,
          onPressed: () {
            if (previous != null) unawaited(_switchEpisode(previous));
          },
        ),
        const SizedBox(width: AppSpacing.xs),
        _seekButton(seconds: prefs.seekSeconds, forward: false),
        const SizedBox(width: AppSpacing.md),
        _playButton(),
        const SizedBox(width: AppSpacing.md),
        _seekButton(seconds: prefs.seekSeconds, forward: true),
        const SizedBox(width: AppSpacing.xs),
        _centerButton(
          icon: PhosphorIconsRegular.skipForward,
          size: 28,
          tooltip: l10n.nextEpisode,
          enabled: next != null,
          onPressed: () {
            if (next != null) unawaited(_switchEpisode(next));
          },
        ),
      ],
    );
  }

  /// A seek control that shows how many seconds it moves.
  Widget _seekButton({required int seconds, required bool forward}) {
    final AppLocalizations l10n = AppLocalizations.of(context);

    return IconButton(
      onPressed: () => _seekBy(forward ? seconds : -seconds),
      tooltip: forward
          ? l10n.seekForwardSeconds(seconds)
          : l10n.seekBackSeconds(seconds),
      constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
      color: Colors.white,
      icon: _SeekStepIcon(seconds: seconds, forward: forward),
    );
  }

  /// The episode's name, briefly, over the opening seconds.
  Widget _titleCard(AppLocalizations l10n, String title, int number) {
    final ThemeData theme = Theme.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final String? episodeTitle = _currentEpisode?.title?.trim();
    final String badge = _isMovie
        ? l10n.typeMovie
        : numbers.text(l10n.episodeBadge(number));
    final String line = episodeTitle == null || episodeTitle.isEmpty
        ? badge
        : '$badge • $episodeTitle';
    final Duration fade = motionDuration(
      context,
      const Duration(milliseconds: 300),
    );

    return PositionedDirectional(
      start: AppSpacing.md,
      bottom: 88,
      child: IgnorePointer(
        child: AnimatedSlide(
          offset: _titleCardShown ? Offset.zero : const Offset(0, 0.12),
          duration: fade,
          curve: AppCurves.standard,
          child: AnimatedOpacity(
            opacity: _titleCardShown ? 1 : 0,
            duration: fade,
            curve: AppCurves.standard,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                borderRadius: AppRadii.largeShape,
                gradient: LinearGradient(
                  colors: <Color>[
                    Colors.black.withValues(alpha: 0.62),
                    Colors.black.withValues(alpha: 0.10),
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The only control with a circle behind it: play and pause, or a spinner
  /// while the next stream is still getting ready.
  /// The one indicator of the player. It also shows loading and buffering, so
  /// the picture never carries a second spinner on top of the chrome.
  Widget _playButton() {
    final _Phase phase = _phase;
    final bool busy = phase == _Phase.loading || phase == _Phase.buffering;
    final IconData icon = switch (phase) {
      _Phase.playing => PhosphorIconsFill.pause,
      _Phase.ended => PhosphorIconsRegular.arrowCounterClockwise,
      _ => PhosphorIconsFill.play,
    };

    return SizedBox(
      width: 64,
      height: 64,
      child: Material(
        color: Colors.white.withValues(alpha: 0.16),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: phase == _Phase.loading || phase == _Phase.error
              ? null
              : _togglePlay,
          customBorder: const CircleBorder(),
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder:
                        (Widget child, Animation<double> animation) =>
                            ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      icon,
                      key: ValueKey<IconData>(icon),
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// A flat transport icon on a 48dp target; a disabled one stays visible but
  /// dim, never gone.
  Widget _centerButton({
    required IconData icon,
    required double size,
    required String tooltip,
    required VoidCallback onPressed,
    bool enabled = true,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.32,
      child: IconButton(
        onPressed: enabled ? onPressed : null,
        tooltip: tooltip,
        iconSize: size,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        color: Colors.white,
        disabledColor: Colors.white,
        icon: Icon(icon),
      ),
    );
  }

  /// The bottom: the seek bar with its buffered part and the «ends at» line,
  /// then lock, speed, fit and picture-in-picture.
  Widget _bottomBar(AppLocalizations l10n, PlayerPreferences prefs) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DateTime? ends = _endsAt;
    final String endsLabel = ends == null
        ? ''
        : appNumbersOf(context).text(l10n.endsAt(_clockLabel(ends)));
    final TextStyle time = theme.textTheme.labelMedium?.copyWith(
      color: Colors.white,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    ) ??
        const TextStyle(color: Colors.white);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Only this row listens to the position: the bar and its two labels.
          ValueListenableBuilder<Duration>(
            valueListenable: _positionNow,
            builder: (BuildContext context, Duration position, Widget? child) {
              return Row(
                children: <Widget>[
                  SizedBox(
                    width: 56,
                    child: Text(
                      _format(position),
                      maxLines: 1,
                      style: time,
                    ),
                  ),
                  Expanded(
                    child: RepaintBoundary(
                      child: _SeekBar(
                        position: position,
                        duration: _duration,
                        buffer: _buffer,
                        intro: _currentStream?.introRange,
                        activeColor: scheme.primary,
                        onSeek: _seekTo,
                        bubbleBuilder: (Duration value) => _format(value),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      _format(_duration),
                      maxLines: 1,
                      textAlign: TextAlign.end,
                      style: time.copyWith(
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          // The quiet line keeps its own width, so it never squeezes the
          // rail and the rail never squeezes it.
          Padding(
            padding: const EdgeInsetsDirectional.only(start: AppSpacing.xxs),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                endsLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // One rail: server, quality, speed, episodes, lock, rotate and
                // fit fit a wide screen; a narrow one moves the rest into
                // «More», which opens the same panel.
              PlayerToolRail(
                moreTooltip: l10n.settingsTooltip,
                onMore: _openSettingsPanel,
                tools: <PlayerTool>[
                  PlayerTool(
                    icon: PhosphorIconsRegular.hardDrives,
                    tooltip: l10n.serversTooltip,
                    onPressed: _openSettingsPanel,
                  ),
                  PlayerTool(
                    icon: PhosphorIconsRegular.monitorPlay,
                    tooltip: l10n.qualityTitle,
                    onPressed: _openSettingsPanel,
                  ),
                  PlayerTool(
                    label: _speedLabel(_speed),
                    tooltip: '${l10n.speedTitle} · ${_speedLabel(_speed)}',
                    onPressed: _openSettingsPanel,
                  ),
                  PlayerTool(
                    icon: PhosphorIconsRegular.stack,
                    tooltip: l10n.episodesTitle(_episodes.length),
                    onPressed: _openEpisodes,
                  ),
                  PlayerTool(
                    icon: PhosphorIconsRegular.lockSimple,
                    tooltip: l10n.lockTooltip,
                    onPressed: _toggleLock,
                  ),
                  PlayerTool(
                    icon: PhosphorIconsRegular.deviceRotate,
                    tooltip: _rotationLocked
                        ? l10n.rotationUnlockTooltip
                        : l10n.rotationLockTooltip,
                    onPressed: () => unawaited(_toggleRotationLock()),
                  ),
                  PlayerTool(
                    icon: PhosphorIconsRegular.crop,
                    tooltip: l10n.aspectTooltip,
                    onPressed: _cycleFit,
                  ),
                ],
              ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The download state of this episode, in the same place as the other
  /// tools: a ring while it downloads, a check once it is ready.
  Widget _downloadButton(AppLocalizations l10n) {
    final DownloadItem? item = _downloadItem;
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: DownloadStateIcon(
          item: item,
          size: 32,
          baseColor: Colors.white,
          completedColor: Colors.white,
          failedColor: Colors.white,
          trackColor: Colors.white24,
          idleTooltip: l10n.downloadAction,
          busyTooltip: l10n.downloadPreparing,
          completedTooltip: l10n.downloadOfflineReady,
          pausedTooltip: l10n.downloadPaused,
          waitingTooltip: l10n.downloadWaitingWifi,
          failedTooltip: l10n.downloadRetry,
          onIdle: () => _onDownloadTap(null),
          onTap: () => _onDownloadTap(item),
          onRetry: () => _onDownloadTap(item),
        ),
      ),
    );
  }

  Widget _skipIntroButton(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);

    return TextButton.icon(
      onPressed: _skipIntro,
      style: TextButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.5),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        textStyle: theme.textTheme.labelMedium,
      ),
      icon: const Icon(PhosphorIconsRegular.fastForward, size: 16),
      label: Text(l10n.skipIntro),
    );
  }

  /// The next episode, thirty seconds out: its picture, its number and name,
  /// its length, and — when auto-play is on — the ten second countdown that
  /// plays it. Dismissing it is remembered for that episode.
  Widget _nextCard(
    AppLocalizations l10n,
    Episode next,
    int remainingSeconds,
    PlayerPreferences prefs,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppNumbers numbers = appNumbersOf(context);
    final String image = next.thumbnailUrl ?? (_launch?.anime.coverUrl ?? '');
    final int countdown = remainingSeconds.clamp(0, 10);
    final double ring = ((10 - countdown) / 10).clamp(0.0, 1.0);
    final String? nextTitle = next.title?.trim();
    final Duration? nextDuration = next.duration;
    final double scale =
        MediaQuery.sizeOf(context).width >= 900 ? 1.15 : 1.0;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: motionDuration(context, const Duration(milliseconds: 300)),
      curve: AppCurves.standard,
      builder: (BuildContext context, double value, Widget? child) {
        return Transform.translate(
          offset: Offset(0, (1 - value) * 34),
          child: child,
        );
      },
      child: Container(
        width: 268 * scale,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.62),
          borderRadius: AppRadii.largeShape,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AspectRatio(
              aspectRatio: 16 / 9,
              child: image.isEmpty
                  ? ColoredBox(color: scheme.surfaceContainerHighest)
                  : AppNetworkImage(
                      url: image,
                      radius: 0,
                      cacheWidth: 640,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.nextEpisodeTitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  Text(
                    numbers.text(l10n.episodeBadge(next.number)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (nextTitle != null && nextTitle.isNotEmpty)
                    Text(
                      nextTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  if (nextDuration != null)
                    Text(
                      numbers.duration(nextDuration),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white54,
                      ),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: <Widget>[
                      if (prefs.autoPlayNext)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          child: CircularPercentIndicator(
                            radius: 15 * scale,
                            lineWidth: 2.5,
                            percent: ring,
                            circularStrokeCap: CircularStrokeCap.round,
                            progressColor: scheme.primary,
                            backgroundColor: Colors.white24,
                            center: Text(
                              numbers.text(countdown.toString()),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => unawaited(_switchEpisode(next)),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 34),
                            padding: EdgeInsets.zero,
                            textStyle: theme.textTheme.labelMedium,
                          ),
                          child: Text(
                            prefs.autoPlayNext
                                ? l10n.nextPlayNow
                                : l10n.play,
                          ),
                        ),
                      ),
                      if (prefs.autoPlayNext)
                        TextButton(
                          onPressed: () => setState(
                            () => _nextDismissedRefs.add(_episodeRef.opaque),
                          ),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: AppSpacing.xs,
                            ),
                            textStyle: theme.textTheme.labelSmall,
                          ),
                          child: Text(l10n.cancel),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resumeView(Duration target, AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return PositionedDirectional(
      top: 64,
      start: AppSpacing.md,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          4,
          AppSpacing.xxs,
          4,
        ),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: AppRadii.pillShape,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              PhosphorIconsRegular.clockCounterClockwise,
              size: 16,
              color: Colors.white70,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              l10n.resumeFrom(_format(target)),
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
            ),
            TextButton(
              onPressed: () {
                _seekTo(Duration.zero);
                setState(() => _resumePill = false);
              },
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.xs,
                ),
                textStyle: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(l10n.playFromStart),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String message) {
    final ThemeData theme = Theme.of(context);

    return Positioned(
      top: 28,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: AppRadii.pillShape,
          ),
          child: Text(
            message,
            style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _boostBadge() {
    final ThemeData theme = Theme.of(context);

    return Positioned(
      top: 28,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: AppRadii.pillShape,
          ),
          child: Text(
            appNumbersOf(context).text('$_boostMultiple×'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _levelIndicator() {
    final bool right = _levelRight;

    return PositionedDirectional(
      top: 0,
      bottom: 0,
      start: right ? null : AppSpacing.lg,
      end: right ? AppSpacing.lg : null,
      child: Center(
        child: Container(
          width: 46,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: AppRadii.pillShape,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_levelIcon, size: 20, color: Colors.white),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                height: 96,
                width: 6,
                child: RotatedBox(
                  quarterTurns: 3,
                  child: ClipRRect(
                    borderRadius: AppRadii.pillShape,
                    child: LinearProgressIndicator(
                      value: _levelValue,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      color: Colors.white,
                      minHeight: 6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${(_levelValue * 100).round()}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seekPreviewView(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    final Duration target = _seekPreview!;
    final int delta = (target - _position).inSeconds;

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: AppRadii.largeShape,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${delta >= 0 ? '+' : '−'}${_format(Duration(seconds: delta.abs()))}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _format(target),
              style: theme.textTheme.labelMedium?.copyWith(
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Everything that is not a transport control lives here: servers, quality,
  /// subtitles, speed, the night filter, the sleep timer, rotation, incognito,
  /// the memory, a reload and the report. One panel, one scroll.
  Widget _settingsPanel(AppLocalizations l10n) {
    final VideoStream? stream = _currentStream;
    final List<VideoStream> qualities = _servers.isEmpty
        ? const <VideoStream>[]
        : _ordered(_servers[_serverIndex]);
    final List<VideoSubtitle> subtitles =
        stream?.subtitles ?? const <VideoSubtitle>[];
    final String qualityValue = stream == null || stream.quality.isEmpty
        ? l10n.qualityAuto
        : stream.quality;
    final String subtitleValue = _subtitleLanguage ?? l10n.subtitlesOff;

    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _panel = _Panel.none),
        child: PlayerPanelHost(
          title: l10n.settingsTooltip,
          onClose: () => setState(() => _panel = _Panel.none),
          children: [
            if (_servers.length > 1)
              PlayerPanelSection(
                title: l10n.serversTooltip,
                value: _serverLabel(l10n),
                children: <Widget>[
                  for (int index = 0; index < _servers.length; index++)
                    PlayerPanelOption(
                      label: l10n.serverLabel(index + 1),
                      selected: index == _serverIndex,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (_failedServers.contains(index))
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                end: AppSpacing.xxs,
                              ),
                              child: Icon(
                                PhosphorIconsRegular.warningCircle,
                                size: 16,
                                color: Colors.white.withValues(alpha: 0.54),
                              ),
                            ),
                          Text(
                            PlayerQuality.valueLabel(
                              _servers[index].best,
                              l10n.qualityAuto,
                            ),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: Colors.white54),
                          ),
                        ],
                      ),
                      onTap: () => _chooseServer(index),
                    ),
                ],
              ),
            PlayerPanelSection(
              title: l10n.qualityTitle,
              value: qualityValue,
              children: [
                // The selected server's real renditions, one per label. When
                // it publishes no label there is one honest choice: Auto.
                if (qualities.isEmpty)
                  PlayerPanelOption(
                    label: l10n.qualityAuto,
                    selected: true,
                    onTap: () {},
                  )
                else
                  for (final VideoStream quality in qualities)
                    PlayerPanelOption(
                      label: PlayerQuality.label(quality, l10n.qualityAuto),
                      selected: stream == quality,
                      onTap: () => _chooseQuality(quality),
                    ),
              ],
            ),
            PlayerPanelSection(
              title: l10n.speedTitle,
              children: [
                PlayerPanelChips(
                  children: [
                    for (final double speed in _speeds)
                      PlayerPanelChip(
                        label: _speedLabel(speed),
                        selected: (_speed - speed).abs() < 0.001,
                        onTap: () => _setSpeed(speed),
                      ),
                  ],
                ),
              ],
            ),
            if (subtitles.isNotEmpty)
              PlayerPanelSection(
                title: l10n.subtitlesTitle,
                value: subtitleValue,
                children: [
                  PlayerPanelOption(
                    label: l10n.subtitlesOff,
                    selected: _subtitleLanguage == null,
                    onTap: () => _setSubtitle(null),
                  ),
                  for (final VideoSubtitle subtitle in subtitles)
                    PlayerPanelOption(
                      label: subtitle.language,
                      selected: _subtitleLanguage == subtitle.language,
                      onTap: () => _setSubtitle(subtitle),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  PlayerPanelChips(
                    children: [
                      for (int size = 0; size < 3; size++)
                        PlayerPanelChip(
                          label: switch (size) {
                            0 => l10n.subtitleSizeSmall,
                            2 => l10n.subtitleSizeLarge,
                            _ => l10n.subtitleSizeMedium,
                          },
                          selected: _prefs.subtitleSize == size,
                          onTap: () => ref
                              .read(playerPreferencesProvider.notifier)
                              .update(_prefs.copyWith(subtitleSize: size)),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      for (final Color color in const <Color>[
                        Colors.white,
                        Color(0xFFFFEB3B),
                        Color(0xFF4DD0E1),
                        Color(0xFF81C784),
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.xs,
                          ),
                          child: PlayerPanelSwatch(
                            color: color,
                            selected: _prefs.subtitleColor == color.toARGB32(),
                            onTap: () => ref
                                .read(playerPreferencesProvider.notifier)
                                .update(
                                  _prefs.copyWith(
                                    subtitleColor: color.toARGB32(),
                                  ),
                                ),
                          ),
                        ),
                    ],
                  ),
                  PlayerPanelOption(
                    label: l10n.subtitleBackground,
                    selected: _prefs.subtitleBackground != 0,
                    onTap: () => ref
                        .read(playerPreferencesProvider.notifier)
                        .update(
                          _prefs.copyWith(
                            subtitleBackground: _prefs.subtitleBackground == 0
                                ? 1
                                : 0,
                          ),
                        ),
                  ),
                ],
              ),
            PlayerPanelSection(
              title: l10n.nightFilterTitle,
              children: <Widget>[
                PlayerPanelOption(
                  label: l10n.nightFilterStrength,
                  selected: _prefs.nightFilter > 0,
                  onTap: () {
                    final int next = _prefs.nightFilter > 0 ? 0 : 40;
                    unawaited(
                      ref
                          .read(playerPreferencesProvider.notifier)
                          .update(_prefs.copyWith(nightFilter: next)),
                    );
                  },
                ),
                Slider(
                  value: _prefs.nightFilter.toDouble(),
                  max: 100,
                  divisions: 20,
                  activeColor: Theme.of(context).colorScheme.primary,
                  onChanged: (double value) => unawaited(
                    ref
                        .read(playerPreferencesProvider.notifier)
                        .update(_prefs.copyWith(nightFilter: value.round())),
                  ),
                ),
              ],
            ),
            PlayerPanelOption(
              label: l10n.playerMemoryReset,
              selected: false,
              onTap: _resetMemory,
            ),
            PlayerPanelSection(
              title: l10n.sleepTimerTitle,
              children: [
                PlayerPanelOption(
                  label: l10n.sleepOff,
                  selected: _sleep == null,
                  onTap: () => _setSleep(null),
                ),
                for (final int minutes in const <int>[15, 30, 45, 60])
                  PlayerPanelOption(
                    label: l10n.sleepMinutes(minutes),
                    selected: _sleep == Duration(minutes: minutes),
                    onTap: () => _setSleep(Duration(minutes: minutes)),
                  ),
                PlayerPanelOption(
                  label: l10n.sleepEndOfEpisode,
                  selected: _sleep == Duration.zero,
                  onTap: () => _setSleep(Duration.zero),
                ),
              ],
            ),
            PlayerPanelDivider(),
            PlayerPanelOption(
              label: _rotationLocked
                  ? l10n.rotationUnlockTooltip
                  : l10n.rotationLockTooltip,
              selected: _rotationLocked,
              onTap: _toggleRotationLock,
            ),
            PlayerPanelOption(
              label: l10n.pipTooltip,
              selected: _inPip,
              onTap: _enterPip,
            ),
            PlayerPanelOption(
              label: l10n.incognitoMode,
              selected: ref.watch(incognitoProvider),
              onTap: () => ref
                  .read(incognitoProvider.notifier)
                  .set(!ref.read(incognitoProvider)),
            ),
            PlayerPanelDivider(),
            PlayerPanelOption(
              label: l10n.retry,
              selected: false,
              onTap: () => unawaited(_reloadStreams()),
            ),
            PlayerPanelOption(
              label: l10n.reportProblemAction,
              selected: false,
              onTap: _openReport,
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the one panel from anywhere: the settings button, the speed figure
  /// and the seek bar's neighbours all land here.
  void _openSettingsPanel() {
    setState(() {
      _panel = _panel == _Panel.settings ? _Panel.none : _Panel.settings;
      _overlay = true;
    });
  }

  String _serverLabel(AppLocalizations l10n) {
    final String quality = PlayerQuality.valueLabel(
      _currentStream,
      l10n.qualityAuto,
    );
    return '${l10n.serverLabel(_serverIndex + 1)} · $quality';
  }

  /// Re-reads the servers and opens the same episode again at this position.
  Future<void> _reloadStreams() async {
    setState(() {
      _panel = _Panel.none;
      _overlay = true;
    });
    _refreshedStreams = false;
    _failedServers.clear();
    await _loadServers(keep: _position);
  }

  void _openReport() {
    setState(() {
      _panel = _Panel.none;
      _overlay = true;
    });
    AppSheets.raw<void>(
      context,
      builder: (BuildContext ctx) => ProblemReportSheet(
        animeTitle: _animeSummary?.title,
        episodeNumber: _currentEpisode?.number,
      ),
    );
  }

  /// The episode list, in the same sheet as every other list of the app.
  /// The episode list in the same panel component as everything else: a side
  /// panel on a wide screen, a bottom sheet in portrait.
  void _openEpisodes() {
    if (_episodes.isEmpty) return;
    setState(() {
      _panel = _Panel.episodes;
      _overlay = true;
    });
  }

  Widget _episodesPanel(AppLocalizations l10n) {
    final AppNumbers numbers = appNumbersOf(context);
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _panel = _Panel.none),
        child: PlayerPanelHost(
          title: l10n.episodesTitle(_episodes.length),
          onClose: () => setState(() => _panel = _Panel.none),
          children: <Widget>[
            for (final Episode episode in _episodes)
              PlayerPanelOption(
                label: episode.title == null || episode.title!.trim().isEmpty
                    ? numbers.text(l10n.episodeBadge(episode.number))
                    : '${numbers.text(l10n.episodeBadge(episode.number))} · '
                          '${episode.title!.trim()}',
                selected: episode.ref == _episodeRef,
                onTap: () {
                  setState(() => _panel = _Panel.none);
                  if (episode.ref != _episodeRef) {
                    unawaited(_switchEpisode(episode));
                  }
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseServer(int index) async {
    if (index == _serverIndex) {
      setState(() => _panel = _Panel.none);
      return;
    }
    final Duration keep = _position;
    final List<VideoStream> ordered = _ordered(_servers[index]);
    if (ordered.isEmpty) return;
    final int preferred = _preferred(ordered);
    setState(() {
      _panel = _Panel.none;
      _candidates = _buildCandidates(index, preferred);
      _candidate = 0;
      _switching = false;
    });
    await _openCandidate(keep: keep);
  }

  Future<void> _chooseQuality(VideoStream quality) async {
    final Duration keep = _position;
    final List<VideoStream> ordered = _ordered(_servers[_serverIndex]);
    final int index = ordered.indexOf(quality);
    if (index < 0) return;
    setState(() {
      _candidates = _buildCandidates(_serverIndex, index);
      _candidate = 0;
      _switching = false;
    });
    await _openCandidate(keep: keep);
  }

  void _setSubtitle(VideoSubtitle? subtitle) {
    if (subtitle == null) {
      unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
    } else {
      unawaited(
        _player.setSubtitleTrack(
          SubtitleTrack.uri(
            subtitle.url,
            title: subtitle.language,
            language: subtitle.language,
          ),
        ),
      );
    }
    setState(() => _subtitleLanguage = subtitle?.language);
    _memory = _memory.withSubtitle(subtitle?.language);
    unawaited(ref.read(playerMemoryProvider).write(_animeRef, _memory));
  }

  String _speedLabel(double value) {
    final AppNumbers numbers = appNumbersOf(context);
    final String label = value == value.roundToDouble()
        ? numbers.decimal(value)
        : numbers.text(value.toString());
    return '$label×';
  }

  String _format(Duration duration) =>
      appNumbersOf(context).duration(duration);
}

class _Scrim extends StatelessWidget {
  const _Scrim({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final bool top = alignment == Alignment.topCenter;

    return Align(
      alignment: alignment,
      child: IgnorePointer(
        child: Container(
          height: 176,
          decoration: BoxDecoration(
            // A soft three-stop wash instead of one hard fade: the icons stay
            // readable and the picture is never cut by a visible edge.
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: <Color>[
                Colors.black.withValues(alpha: 0.62),
                Colors.black.withValues(alpha: 0.28),
                Colors.black.withValues(alpha: 0),
              ],
              stops: const <double>[0, 0.45, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// A circular arrow with the number of seconds it jumps in its middle, so the
/// two seek controls say «۱۰» themselves.
class _SeekStepIcon extends StatelessWidget {
  const _SeekStepIcon({required this.seconds, required this.forward});

  final int seconds;
  final bool forward;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Icon(
            forward
                ? PhosphorIconsRegular.arrowClockwise
                : PhosphorIconsRegular.arrowCounterClockwise,
            size: 34,
            color: Colors.white,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 1),
            child: Text(
              appNumbersOf(context).text('$seconds'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                height: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.size = 22,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Plain icon, 48dp target: the circle is reserved for play and pause.
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      iconSize: size,
      color: Colors.white,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(icon),
    );
  }
}

/// The thin seek bar that thickens while dragging, with a thumb and a time
/// bubble above it.
class _SeekBar extends StatefulWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.buffer,
    required this.activeColor,
    required this.onSeek,
    required this.bubbleBuilder,
    this.intro,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;

  /// The intro the source published, when it published one.
  final ({Duration start, Duration end})? intro;
  final Color activeColor;
  final ValueChanged<Duration> onSeek;
  final String Function(Duration value) bubbleBuilder;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  bool _dragging = false;
  double _fraction = 0;

  double get _progress {
    if (widget.duration.inMilliseconds <= 0) return 0;
    return (widget.position.inMilliseconds / widget.duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  void _update(Offset local, double width) {
    final double fraction = (local.dx / width).clamp(0.0, 1.0);
    setState(() {
      _dragging = true;
      _fraction = fraction;
    });
  }

  /// A quiet segment over the intro range, only when the source published it.
  Widget _introMarker(
    double width,
    Duration duration,
    ({Duration start, Duration end}) intro,
  ) {
    if (duration.inMilliseconds <= 0) return const SizedBox.shrink();
    final double start = (intro.start.inMilliseconds / duration.inMilliseconds)
        .clamp(0.0, 1.0);
    final double end = (intro.end.inMilliseconds / duration.inMilliseconds)
        .clamp(0.0, 1.0);
    if (end <= start) return const SizedBox.shrink();
    return Positioned(
      left: start * width,
      width: (end - start) * width,
      top: 0,
      bottom: 0,
      child: Center(
        child: Container(
          height: 3,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            borderRadius: AppRadii.pillShape,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double value = _dragging ? _fraction : _progress;
        final Duration shown = _dragging
            ? Duration(
                milliseconds: (widget.duration.inMilliseconds * _fraction)
                    .round(),
              )
            : widget.position;

        void seek(Offset local) {
          final Duration target = Duration(
            milliseconds: (widget.duration.inMilliseconds * _fraction).round(),
          );
          widget.onSeek(target);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (DragStartDetails details) =>
              _update(details.localPosition, width),
          onHorizontalDragUpdate: (DragUpdateDetails details) =>
              _update(details.localPosition, width),
          onHorizontalDragEnd: (DragEndDetails details) {
            seek(Offset.zero);
            setState(() => _dragging = false);
          },
          onTapDown: (TapDownDetails details) =>
              _update(details.localPosition, width),
          onTapUp: (TapUpDetails details) {
            seek(details.localPosition);
            setState(() => _dragging = false);
          },
          child: SizedBox(
            height: 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: _dragging ? 5 : 3,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: AppRadii.pillShape,
                    ),
                  ),
                ),
                if (widget.intro != null)
                  _introMarker(width, widget.duration, widget.intro!),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: widget.duration.inMilliseconds <= 0
                        ? 0
                        : (widget.buffer.inMilliseconds /
                                  widget.duration.inMilliseconds)
                              .clamp(0.0, 1.0),
                    child: Container(
                      height: _dragging ? 5 : 3,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.35),
                        borderRadius: AppRadii.pillShape,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: value,
                    child: Container(
                      height: _dragging ? 5 : 3,
                      decoration: BoxDecoration(
                        color: widget.activeColor,
                        borderRadius: AppRadii.pillShape,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(value * 2 - 1, 0),
                  child: AnimatedOpacity(
                    opacity: _dragging ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: widget.activeColor,
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_dragging)
                  Positioned(
                    bottom: 26,
                    left: (value * width - 30).clamp(0.0, width - 60),
                    child: Container(
                      width: 60,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.all(
                          Radius.circular(AppRadii.small),
                        ),
                      ),
                      child: Text(
                        widget.bubbleBuilder(shown),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// media_kit's player behind the lifecycle controller, so the teardown order
/// (save, stop, dispose) is the same everywhere and is proven by a fake.
class _MediaKitAudioEngine implements PlayerAudioEngine {
  _MediaKitAudioEngine(this._player);

  final Player _player;

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
