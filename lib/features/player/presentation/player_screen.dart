import 'dart:async';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/anime_repository.dart';
import 'package:anilord/core/sources/failures/anime_failure.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/video_stream.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/sources/stream_resolver.dart';
import 'package:anilord/core/sources/support/source_http.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/episode_cover.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/data/download_service.dart';
import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';
import 'package:anilord/features/downloads/presentation/download_actions.dart';
import 'package:anilord/features/downloads/presentation/widgets/download_state_icon.dart';
import 'package:anilord/features/library/data/library_providers.dart';
import 'package:anilord/features/library/domain/watch_progress.dart';
import 'package:anilord/features/player/data/screenshot_service.dart';
import 'package:anilord/features/player/domain/playback_rules.dart';
import 'package:anilord/features/player/domain/player_anime_options.dart';
import 'package:anilord/features/player/domain/player_buffer_profile.dart';
import 'package:anilord/features/player/domain/player_chrome.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';
import 'package:anilord/features/player/domain/player_session_guard.dart';
import 'package:anilord/features/player/domain/server_scores.dart';
import 'package:anilord/features/player/presentation/widgets/player_controls.dart';
import 'package:anilord/features/player/presentation/widgets/player_sheets.dart';
import 'package:anilord/features/settings/domain/problem_report.dart';
import 'package:anilord/features/settings/presentation/widgets/problem_report_sheet.dart';
import 'package:anilord/features/watch_stats/data/watch_stats_providers.dart';
import 'package:floating/floating.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:share_plus/share_plus.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class _Candidate {
  const _Candidate(this.server, this.stream);

  final int server;
  final int stream;
}

class _DeviceMemory {
  const _DeviceMemory(this.totalRamMb, this.lowRamDevice);

  final int totalRamMb;
  final bool lowRamDevice;
}

/// The full-screen player: streaming through media_kit with the source
/// headers, its own controls, gestures, settings sheet, failover and PiP.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({this.opaque, this.launch, super.key});

  final String? opaque;
  final PlayerLaunch? launch;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _mediaChannel = MethodChannel(
    'com.anilord.app/media',
  );

  static const Duration _hideDelay = Duration(seconds: 3);

  Player? _playerInstance;
  Player get _player => _playerInstance!;

  VideoController? _video;
  EpisodeRef _episodeRef = const EpisodeRef(
    sourceId: 'unknown',
    animeKey: 'unknown',
    key: '1',
  );
  PlayerLaunch? _launch;
  AnimeSummary? _loadedSummary;
  bool _fatal = false;
  bool _started = false;

  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];
  final PlayerAudioSession _audioSession = PlayerAudioSession(
    onError: (String scope, Object error) =>
        DiagnosticsLog.instance.error('player/$scope', error),
  );
  final SingleEngineGuard _engineGuard = SingleEngineGuard();
  PlayerBufferProfile? _bufferProfile;
  Future<_DeviceMemory>? _memoryFuture;
  Future<List<ResolvedServer>>? _resolving;
  List<ResolvedServer>? _latestResolved;
  int _resolveGeneration = 0;
  bool _serversReady = false;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  bool _ready = false;
  bool _hasStartedPlayback = false;
  bool _software = false;

  PlaybackErrorKind? _errorKind;
  String? _lastError;

  bool _overlay = true;
  bool _locked = false;
  bool _lockHint = false;
  Timer? _hideTimer;
  Timer? _lockTimer;

  List<VideoServer> _servers = const <VideoServer>[];
  List<String> _serverKeys = const <String>[];
  List<_Candidate> _candidates = const <_Candidate>[];
  final Set<int> _failedServers = <int>{};
  bool _manualServerSelection = false;
  bool _refreshedStreams = false;
  int _startupFailovers = 0;
  Timer? _errorFailover;
  int _candidate = 0;
  int _serverIndex = 0;
  int _streamIndex = 0;
  bool _loading = true;
  bool _switching = false;
  bool _offline = false;
  bool _completed = false;
  bool _failoverBusy = false;
  Stopwatch? _openStopwatch;
  DateTime? _openAt;
  bool _openAttempted = false;
  DateTime _lastAdvanceAt = DateTime.now();
  Duration _lastAdvancePosition = Duration.zero;
  Stopwatch? _playWatch;
  Timer? _watchdog;
  int _lowBufferChecks = 0;
  int _highBufferChecks = 0;
  int _lastStartMs = 0;
  String? _prefetchedFor;

  String? _pill;
  Timer? _pillTimer;

  WatchProgress? _saved;
  bool _resumeHandled = false;
  bool _resumePill = false;
  Duration? _resumeTarget;
  Timer? _resumeTimer;

  List<Episode> _episodes = const <Episode>[];
  bool _nextDismissed = false;
  Timer? _nextCardTimer;

  bool _introUsed = false;
  bool _outroUsed = false;
  bool _showTitleCard = false;
  Timer? _titleTimer;

  double _speed = 1;
  double _boostFrom = 1;
  bool _boosting = false;
  Timer? _boostTimer;
  PlayerFit _fit = PlayerFit.contain;
  double _nightWarmth = 0;
  bool _rotationLocked = false;
  String? _subtitleLanguage;
  List<AudioTrack> _audioTracks = const <AudioTrack>[];
  String? _audioTrackId;
  AudioTrack? _selectedAudioTrack;

  Duration? _sleep;
  Timer? _sleepTimer;
  bool _sleepAtEnd = false;

  double _volume = 0.5;
  double _brightness = 0.5;
  Axis? _drag;
  Offset _dragStart = Offset.zero;
  Duration _dragStartPosition = Duration.zero;
  Duration? _seekPreview;
  int _doubleSide = 0;
  int _doubleTotal = 0;
  String? _seekFeedback;
  Timer? _doubleTimer;

  bool _levelShown = false;
  bool _levelRight = false;
  IconData _levelIcon = AppIcons.speakerHigh;
  double _levelValue = 0;
  Timer? _levelTimer;

  bool _watchedMarked = false;
  bool _libraryMarked = false;
  DateTime? _statsTick;
  bool _statsCounting = false;
  bool _appActive = true;
  bool _inPip = false;
  bool _sheetOpen = false;
  Timer? _saveTimer;
  Timer? _statsFlushTimer;
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  int? _battery;

  final ProgressThrottle _progressThrottle = ProgressThrottle();
  final PlayerChrome _chrome = PlayerChrome();
  late final ScreenBrightness _brightnessApi = ScreenBrightness();
  late final ValueNotifier<PlayerSheetSnapshot> _sheet =
      ValueNotifier<PlayerSheetSnapshot>(_emptySnapshot());

  AnimeRef get _animeRef => _episodeRef.anime;
  PlayerPreferences get _prefs => ref.read(playerPreferencesProvider);
  AnimeSummary? get _summary => _launch?.anime ?? _loadedSummary;
  bool get _isMovie => (_summary?.type ?? AnimeType.unknown) == AnimeType.movie;

  Episode? get _currentEpisode {
    for (final Episode episode in _episodes) {
      if (episode.ref == _episodeRef) return episode;
    }
    return null;
  }

  /// The episode's own number. Only the catalogue's value, the number passed
  /// by the card and the saved progress are trusted; an opaque source key is
  /// never read as a number.
  int get _episodeNumber => playerEpisodeNumber(
    fromEpisode: _currentEpisode?.number,
    fromLaunch: widget.launch?.episodeNumber,
    fromSaved: _saved?.episodeNumber,
  );

  String? get _episodeTitle {
    final Episode? current = _currentEpisode;
    if (current?.title != null && current!.title!.isNotEmpty) {
      return current.title;
    }
    final String? launched = widget.launch?.episodeTitle;
    if (launched != null && launched.isNotEmpty) return launched;
    return null;
  }

  IntroWindow? get _introWindow {
    final Episode? current = _currentEpisode;
    final int? start = current?.introStartSeconds;
    final int? end = current?.introEndSeconds;
    if (start == null || end == null || end <= start) return null;
    return IntroWindow(
      start: Duration(seconds: start),
      end: Duration(seconds: end),
    );
  }

  Duration? get _creditsStart {
    final Episode? current = _currentEpisode;
    final int? start = current?.introEndSeconds;
    if (start == null || start <= 0) return null;
    // Sources rarely publish credits, so the last 30 seconds stand in only
    // when the episode is short; otherwise credits are unknown.
    return null;
  }

  PlayerSheetSnapshot _emptySnapshot() => const PlayerSheetSnapshot(
    serverCount: 0,
    serverIndex: 0,
    qualityHeights: <int>[],
    selectedHeight: 0,
    autoQuality: false,
    subtitles: <VideoSubtitle>[],
    subtitleLanguage: null,
    audioLabels: <String>[],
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enterPlayerChrome();
    // Resolution starts the moment the screen is created, in parallel with
    // the first frame and the engine setup; playback opens the first verified
    // mirror without waiting for the rest.
    _episodeRef = EpisodeRef.parse(widget.opaque) ?? _episodeRef;
    _launch = widget.launch;
    _memoryFuture = _readDeviceMemory();
    _resolving = _beginResolve();
    unawaited(_resolving!.then<void>((_) {}, onError: (Object _) {}));
    ref.listenManual<PlayerPreferences>(playerPreferencesProvider, (
      PlayerPreferences? previous,
      PlayerPreferences next,
    ) {
      if (!mounted) return;
      if (previous != null && next.speed != previous.speed) {
        _speed = next.speed;
        unawaited(_player.setRate(_speed));
      }
      if (_nightWarmth != next.nightWarmth) {
        _nightWarmth = next.nightWarmth;
      }
      if (previous != null &&
          (previous.loudnessNormalize != next.loudnessNormalize ||
              previous.dialogueBoost != next.dialogueBoost)) {
        _applyAudioFilters();
      }
      if (previous != null &&
          previous.autoQuality != next.autoQuality &&
          next.autoQuality) {
        _chooseAutoQuality();
      }
      _refreshSheet();
      setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_start());
  }

  void _enterPlayerChrome() {
    unawaited(_chrome.enter());
  }

  /// Portrait and the normal system chrome, whatever path left the player.
  void _restoreSystemUi() {
    unawaited(_chrome.restore());
  }

  Future<void> _start() async {
    try {
      final _DeviceMemory memory = await _memoryFuture!.timeout(
        const Duration(milliseconds: 300),
        onTimeout: () => const _DeviceMemory(0, false),
      );
      final PlayerBufferProfile profile = choosePlayerBufferProfile(
        totalRamMb: memory.totalRamMb,
        lowRamDevice: memory.lowRamDevice,
        bitrateKbps: _estimateKbps(),
        dataSaver: ref.read(dataSaverActiveProvider),
      );
      _bufferProfile = profile;
      DiagnosticsLog.instance.event(
        'player',
        'buffer=${profile.label} ram=${memory.totalRamMb}MB '
            'lowRam=${memory.lowRamDevice} bufferSize='
            '${profile.bufferBytes ~/ (1024 * 1024)}MiB '
            'demuxer=${profile.demuxerMaxLabel} '
            'back=${profile.demuxerBackLabel} '
            'cacheSecs=${profile.cacheSecs} '
            'readaheadSecs=${profile.readaheadSecs}',
      );
      final PlayerPreferences prefs = _prefs;
      _speed = prefs.speed;
      _nightWarmth = prefs.nightWarmth;
      _fit = PlayerFit.contain;
      final PlayerAnimeOptions remembered = ref
          .read(playerAnimeOptionsProvider.notifier)
          .optionsFor(_animeRef);
      _speed = remembered.speed ?? prefs.speed;
      _fit = remembered.fit ?? PlayerFit.contain;
      _subtitleLanguage = remembered.subtitleLanguage;

      await _disposePlayer();
      final Player created = Player(
        configuration: PlayerConfiguration(
          bufferSize: profile.bufferBytes,
          title: 'Anilord',
        ),
      );
      _engineGuard.engineCreated();
      _playerInstance = created;
      _video = VideoController(created);
      _applyMpvTuning(created);
      _fatal = false;
      _listen();
      unawaited(_setupAudio());
      unawaited(_readLevels());
      _loadSaved();
      unawaited(_loadEpisodes());
      unawaited(_loadSummary());
      _armWatchdog();
      unawaited(_loadServers());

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
      _clockTimer?.cancel();
      _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
        unawaited(_readBattery());
      });
      unawaited(_readBattery());
    } on Object {
      _fatal = true;
      _loading = false;
      _restoreSystemUi();
    }
    if (mounted) setState(() {});
    _refreshSheet();
  }

  Future<void> _disposePlayer() async {
    final Player? old = _playerInstance;
    _playerInstance = null;
    _video = null;
    if (old == null) return;
    try {
      await old.stop();
    } on Object {
      // Already stopped.
    }
    try {
      await old.dispose();
    } on Object {
      // Already disposed.
    }
    _engineGuard.engineReleased();
  }

  Future<_DeviceMemory> _readDeviceMemory() async {
    try {
      final Map<String, dynamic>? raw = await _mediaChannel
          .invokeMapMethod<String, dynamic>('deviceMemory')
          .timeout(const Duration(milliseconds: 300));
      if (raw == null) return const _DeviceMemory(0, false);
      final Object? ram = raw['totalRamMb'];
      final Object? low = raw['lowRam'];
      return _DeviceMemory(
        ram is num ? ram.toInt() : 0,
        low is bool && low,
      );
    } on Object {
      return const _DeviceMemory(0, false);
    }
  }

  void _applyMpvTuning(Player player) {
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    final PlayerBufferProfile profile =
        _bufferProfile ??
        choosePlayerBufferProfile(totalRamMb: 0, lowRamDevice: false);
    platform.setProperty('hwdec', 'auto-safe');
    platform.setProperty('cache', 'yes');
    platform.setProperty('cache-secs', '${profile.cacheSecs}');
    platform.setProperty('demuxer-max-bytes', profile.demuxerMaxLabel);
    platform.setProperty('demuxer-max-back-bytes', profile.demuxerBackLabel);
    platform.setProperty('demuxer-readahead-secs', '${profile.readaheadSecs}');
    if (kDebugMode) {
      platform.setProperty('terminal', 'yes');
      platform.setProperty('msg-level', 'all=warn');
      player.stream.log.listen((log) {
        debugPrint('[mpv] ${log.prefix}: ${log.text}');
      });
    }
  }

  Future<void> _readBattery() async {
    try {
      final int? level = await _mediaChannel.invokeMethod<int>('batteryLevel');
      if (!mounted) return;
      if (level != null && level >= 0 && level != _battery) {
        setState(() => _battery = level);
      }
    } on Object {
      // No battery reading on this platform.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimers();
    _flushWatchStats();
    for (final StreamSubscription<Object?> sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    unawaited(_audioSession.release());
    unawaited(_saveProgress(force: true));
    unawaited(_deleteAfterWatch());
    unawaited(_disposePlayer());
    unawaited(WakelockPlus.disable());
    unawaited(_brightnessApi.resetApplicationScreenBrightness());
    _sheet.dispose();
    _restoreSystemUi();
    super.dispose();
  }

  void _cancelTimers() {
    _hideTimer?.cancel();
    _lockTimer?.cancel();
    _pillTimer?.cancel();
    _resumeTimer?.cancel();
    _sleepTimer?.cancel();
    _levelTimer?.cancel();
    _doubleTimer?.cancel();
    _titleTimer?.cancel();
    _boostTimer?.cancel();
    _nextCardTimer?.cancel();
    _saveTimer?.cancel();
    _statsFlushTimer?.cancel();
    _clockTimer?.cancel();
    _watchdog?.cancel();
    _errorFailover?.cancel();
  }

  Future<void> _deleteAfterWatch() async {
    if (_offline) return;
    if (!_completed &&
        (_duration <= Duration.zero ||
            _position.inMilliseconds / _duration.inMilliseconds < 0.9)) {
      return;
    }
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
      _player.stream.position.listen(_onPosition),
      _player.stream.duration.listen(_onDuration),
      _player.stream.playing.listen(_onPlaying),
      _player.stream.buffering.listen(_onBuffering),
      _player.stream.buffer.listen((Duration value) {
        if (mounted) _set(() => _buffer = value);
      }),
      _player.stream.error.listen((String value) => _onError(value)),
      _player.stream.completed.listen((bool value) {
        if (value) _onCompleted();
      }),
      _player.stream.tracks.listen((Tracks tracks) {
        if (!mounted) return;
        _set(() {
          _audioTracks = <AudioTrack>[
            for (final AudioTrack track in tracks.audio)
              if (track.id != 'no') track,
          ];
          _refreshAudioSelection();
        });
      }),
      _player.stream.track.listen((Track track) {
        if (!mounted) return;
        _audioTrackId = track.audio.id;
        _refreshSheet();
      }),
    ]);
  }

  void _refreshAudioSelection() {
    if (_audioTracks.isEmpty) {
      _selectedAudioTrack = null;
      return;
    }
    final String currentId = _player.state.track.audio.id;
    int index = _audioTracks.indexWhere(
      (AudioTrack track) => track.id == currentId,
    );
    if (index < 0) {
      index = _audioTracks.indexWhere((AudioTrack t) => t.isDefault == true);
    }
    if (index < 0) index = 0;
    _selectedAudioTrack = _audioTracks[index];
  }

  Future<void> _setupAudio() async {
    await _audioSession.acquire(
      onInterrupt: (bool begin) {
        if (!mounted) return;
        if (begin) {
          _resumeAfterInterruption = _playing;
          unawaited(_player.pause());
        } else if (_resumeAfterInterruption) {
          _resumeAfterInterruption = false;
          if (mounted && _errorKind == null) unawaited(_player.play());
        }
      },
      onNoisy: () {
        _resumeAfterInterruption = false;
        if (mounted) unawaited(_player.pause());
      },
    );
  }

  bool _resumeAfterInterruption = false;

  Future<void> _readLevels() async {
    try {
      final double volume = await VolumeController.instance.getVolume();
      final double brightness = await _brightnessApi.application;
      if (!mounted) return;
      _set(() {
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

  Future<void> _loadSummary() async {
    if (_launch != null) return;
    try {
      final details = await ref.read(animeDetailsProvider(_animeRef).future);
      if (!mounted) return;
      _loadedSummary = details.summary;
      _markLibrary();
      _set(() {});
    } on Object {
      // The title stays empty until the catalogue answers.
    }
  }

  Future<void> _loadEpisodes() async {
    try {
      final List<Episode> episodes = await ref
          .read(animeRepositoryProvider)
          .episodes(_animeRef);
      if (!mounted) return;
      _set(() {
        _episodes = <Episode>[...episodes]
          ..sort((Episode a, Episode b) => a.number.compareTo(b.number));
      });
    } on AnimeFailure {
      // Playback still works without the episode list.
    }
  }

  // ------------------------------------------------------------- streaming

  void _armWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final DateTime now = DateTime.now();
      // The first open gets a few tries, then the failure card comes up: a
      // player that keeps hopping between mirrors looks broken.
      if (_openAttempted &&
          !_ready &&
          _errorKind == null &&
          _openAt != null &&
          now.difference(_openAt!).inSeconds > 10 &&
          (_playing || !_hasStartedPlayback) &&
          !_failoverBusy &&
          _startupFailovers < 3) {
        _startupFailovers++;
        unawaited(_failover());
        return;
      }
      if (_playing &&
          _ready &&
          !_buffering &&
          _duration > Duration.zero &&
          !_completed &&
          !_failoverBusy &&
          now.difference(_lastAdvanceAt) > stallThreshold) {
        unawaited(_failover());
        return;
      }
      _maybeAdaptQuality();
    });
  }

  Future<void> _loadServers({Duration? keep}) async {
    if (!mounted) return;
    _offline = false;
    _errorKind = null;
    _lastError = null;
    _refreshedStreams = false;
    _startupFailovers = 0;
    _errorFailover?.cancel();
    _set(() {
      _loading = true;
      _switching = false;
      _ready = false;
      _hasStartedPlayback = false;
      _openAttempted = false;
      _openAt = null;
    });

    // The mirrors are already resolving (started in initState); this keeps the
    // same pass while the download check runs, so the first frame never waits
    // for that check.
    final repository = ref.read(animeRepositoryProvider);
    _serversReady = false;
    final Future<List<ResolvedServer>> resolving =
        _resolving ??= _beginResolve();
    // Keep the error for the await below even when the download plays first.
    unawaited(resolving.then<void>((_) {}, onError: (Object _) {}));

    // A finished download always plays first, with no network at all.
    try {
      final DownloadItem? offline = await ref.read(
        downloadedEpisodeProvider(_episodeRef).future,
      );
      final String? path = offline?.localPath;
      if (path != null && path.isNotEmpty) {
        try {
          _offline = true;
          _prepareFresh();
          _resetStreamHeaders();
          _openAttempted = true;
          _openAt = DateTime.now();
          _openStopwatch = Stopwatch()..start();
          await _player.open(Media(path), play: true);
          await _player.setRate(_speed);
          _applyAudioFilters();
          _restoreSubtitleFromOptions(const <VideoSubtitle>[]);
          return;
        } on Object catch (error) {
          _offline = false;
          _lastError = error.toString();
        }
      }
    } on Object {
      // Without a local file the player streams as usual.
    }
    if (!mounted) return;

    try {
      final List<ResolvedServer> firstResolved = await resolving;
      _resolving = null;
      if (!mounted) return;
      final List<ResolvedServer> resolved =
          _latestResolved ?? firstResolved;
      List<VideoServer> servers = <VideoServer>[
        for (final ResolvedServer server in resolved) server.toVideoServer(),
      ];
      if (servers.isEmpty) servers = await repository.servers(_episodeRef);
      if (!mounted) return;
      if (servers.isEmpty) {
        _fail(
          ref.read(offlineProvider)
              ? PlaybackErrorKind.offline
              : PlaybackErrorKind.noLinks,
        );
        return;
      }

      _servers = _rankServers(servers);
      _failedServers.clear();
      _manualServerSelection = false;
      _candidate = 0;
      final List<VideoStream> ordered = _ordered(_servers.first);
      final int index = _pickInitialStream(ordered);
      _candidates = _buildCandidates(0, index);
      _serversReady = true;
      _set(() {
        _loading = false;
        _switching = false;
      });
      final bool opened = await _openCandidate(
        keep: keep,
        autoplay: true,
        fresh: keep == null,
      );
      if (!opened) await _failover();
    } on AnimeFailure catch (failure) {
      if (!mounted) return;
      _fail(_kindForFailure(failure));
    } on Object catch (error) {
      if (!mounted) return;
      _lastError = error.toString();
      _fail(
        ref.read(offlineProvider)
            ? PlaybackErrorKind.offline
            : PlaybackErrorKind.serverFailed,
      );
    }
  }

  /// Starts one probe pass; [onUpdate] receives every newly verified server
  /// and the final list without interrupting the current playback.
  Future<List<ResolvedServer>> _beginResolve({bool refresh = false}) {
    final AnimeRepository repository = ref.read(animeRepositoryProvider);
    final int generation = ++_resolveGeneration;
    _latestResolved = null;
    return repository.resolvedServers(
      _episodeRef,
      refresh: refresh,
      probeTimeout: probeTimeoutForKbps(_estimateKbps()),
      onUpdate: (List<ResolvedServer> partial, bool done) =>
          _onServersUpdate(generation, partial, done),
    );
  }

  /// Live update of the numbered server list while probing continues.
  void _onServersUpdate(
    int generation,
    List<ResolvedServer> partial,
    bool done,
  ) {
    if (!mounted || generation != _resolveGeneration) return;
    _latestResolved = partial;
    if (!_serversReady || _offline || _failoverBusy) return;
    final List<VideoServer> fresh = <VideoServer>[
      for (final ResolvedServer server in partial)
        if (!server.isEmpty) server.toVideoServer(),
    ];
    if (fresh.isEmpty) return;
    final Map<String, VideoServer> byKey = <String, VideoServer>{};
    for (final VideoServer server in fresh) {
      byKey[serverIdentity(server)] = server;
    }
    for (final VideoServer server in _servers) {
      byKey.putIfAbsent(serverIdentity(server), () => server);
    }
    // Playback already runs: keep the order and the index still, and only
    // refresh the streams of each mirror. Re-ranking here made the selected
    // server jump under the user while the video played fine.
    if (_ready && !_switching) {
      final List<VideoServer> kept = <VideoServer>[];
      final Set<String> seen = <String>{};
      for (final VideoServer server in _servers) {
        final String key = serverIdentity(server);
        kept.add(byKey[key] ?? server);
        seen.add(key);
      }
      for (final MapEntry<String, VideoServer> entry in byKey.entries) {
        if (seen.add(entry.key)) kept.add(entry.value);
      }
      _servers = kept;
      if (_serverIndex >= _servers.length) _serverIndex = 0;
      if (_servers.isNotEmpty) {
        final int length = _ordered(_servers[_serverIndex]).length;
        if (length > 0) _streamIndex = _streamIndex.clamp(0, length - 1);
      }
      _refreshSheet();
      return;
    }
    final String? currentKey = _serverIndex < _serverKeys.length
        ? _serverKeys[_serverIndex]
        : null;
    final Set<String> failedKeys = <String>{
      for (int i = 0; i < _serverKeys.length; i++)
        if (_failedServers.contains(i)) _serverKeys[i],
    };
    final List<VideoServer> ranked = _rankServers(byKey.values.toList());
    _servers = ranked;
    _failedServers
      ..clear()
      ..addAll(<int>[
        for (int i = 0; i < _serverKeys.length; i++)
          if (failedKeys.contains(_serverKeys[i])) i,
      ]);
    int nextIndex = currentKey == null ? 0 : _serverKeys.indexOf(currentKey);
    if (nextIndex < 0) nextIndex = 0;
    _serverIndex = nextIndex;
    if (_servers.isNotEmpty) {
      final int length = _ordered(_servers[_serverIndex]).length;
      if (length > 0) {
        _streamIndex = _streamIndex.clamp(0, length - 1);
      }
    }
    if (!_switching && _errorKind == null && _servers.isNotEmpty) {
      _candidates = _buildCandidates(_serverIndex, _streamIndex);
      _candidate = 0;
    }
    // Only the sheet notices; playback continues untouched.
    _refreshSheet();
  }

  PlaybackErrorKind _kindForFailure(AnimeFailure failure) {
    if (failure is NetworkFailure || failure is SourceUnavailableFailure) {
      return ref.read(offlineProvider)
          ? PlaybackErrorKind.offline
          : PlaybackErrorKind.serverFailed;
    }
    if (failure is NoServersFailure) return PlaybackErrorKind.noLinks;
    if (failure is NotFoundFailure) return PlaybackErrorKind.noLinks;
    return PlaybackErrorKind.serverFailed;
  }

  List<VideoServer> _rankServers(List<VideoServer> servers) {
    final List<String> keys = <String>[
      for (final VideoServer server in servers) serverIdentity(server),
    ];
    final ServerScoreBook book = ref.read(serverScoreBookProvider);
    final List<int> order = rankServerIndexes(keys: keys, book: book);
    final List<VideoServer> ranked = <VideoServer>[
      for (final int index in order) servers[index],
    ];
    _serverKeys = <String>[for (final int index in order) keys[index]];
    return ranked;
  }

  int _estimateKbps() {
    final int ms = _lastStartMs;
    if (ms <= 0) return 2500;
    if (ms < 1200) return 6000;
    if (ms < 2500) return 2500;
    if (ms < 4500) return 1200;
    return 500;
  }

  int _pickInitialStream(List<VideoStream> ordered) {
    final PlayerPreferences prefs = _prefs;
    return pickQualityIndex(
      streams: ordered,
      preferredQuality: prefs.quality,
      fallbackQuality: prefs.fallbackQuality,
      auto: prefs.autoQuality,
      measuredKbps: _estimateKbps(),
      dataSaver: ref.read(dataSaverActiveProvider),
    );
  }

  List<VideoStream> _ordered(VideoServer server) {
    return <VideoStream>[...server.streams]
      ..sort((VideoStream a, VideoStream b) {
        final int rank = b.qualityRank.compareTo(a.qualityRank);
        if (rank != 0) return rank;
        return a.format.index.compareTo(b.format.index);
      });
  }

  List<_Candidate> _buildCandidates(int server, int stream) {
    final List<_Candidate> result = <_Candidate>[];
    final List<VideoStream> ordered = _ordered(_servers[server]);
    for (
      int index = stream.clamp(0, ordered.isEmpty ? 0 : ordered.length - 1);
      index < ordered.length;
      index++
    ) {
      result.add(_Candidate(server, index));
    }
    for (int next = 0; next < _servers.length; next++) {
      if (next == server) continue;
      final List<VideoStream> other = _ordered(_servers[next]);
      for (int index = 0; index < other.length; index++) {
        result.add(_Candidate(next, index));
      }
    }
    return result;
  }

  VideoStream? get _currentStream {
    if (_servers.isEmpty || _serverIndex >= _servers.length) return null;
    final List<VideoStream> ordered = _ordered(_servers[_serverIndex]);
    if (ordered.isEmpty) return null;
    return ordered[_streamIndex.clamp(0, ordered.length - 1)];
  }

  void _prepareFresh() {
    _resumeHandled = false;
    _completed = false;
    _watchedMarked = false;
    _introUsed = false;
    _outroUsed = false;
    _nextDismissed = false;
    _showTitleCard = false;
    _progressThrottle.reset();
    _prefetchedFor = null;
  }

  Future<bool> _openCandidate({
    Duration? keep,
    bool? autoplay,
    bool fresh = false,
  }) async {
    if (_candidates.isEmpty) return false;
    final _Candidate candidate =
        _candidates[_candidate.clamp(0, _candidates.length - 1)];
    final List<VideoStream> ordered = _ordered(_servers[candidate.server]);
    if (ordered.isEmpty) return false;
    final int index = candidate.stream.clamp(0, ordered.length - 1);
    final VideoStream stream = ordered[index];
    final bool wasPlaying = _playing;
    final bool shouldPlay = autoplay ?? (fresh || wasPlaying);

    if (fresh) _prepareFresh();
    _openStopwatch = Stopwatch()..start();
    _openAt = DateTime.now();
    _openAttempted = true;
    _set(() {
      _serverIndex = candidate.server;
      _streamIndex = index;
      _completed = false;
      _buffering = false;
      _buffer = Duration.zero;
      if (fresh) {
        _position = Duration.zero;
        _duration = Duration.zero;
      }
    });
    _refreshSheet();

    try {
      _applyStreamHeaders(stream);
      final Media media = Media(stream.url, httpHeaders: stream.headers);
      if (keep == null && shouldPlay) {
        await _player.open(media, play: true);
      } else {
        await _player.open(media, play: false);
      }
      await _player.setRate(_speed);
      _applyAudioFilters();
      if (keep != null && keep > const Duration(seconds: 1)) {
        await _waitForDuration();
        await _player.seek(keep);
        if (shouldPlay) await _player.play();
      }
      _restoreSubtitleFromOptions(stream.subtitles);
      _restoreAudio();
      return true;
    } on Object catch (error) {
      _lastError = error.toString();
      return false;
    }
  }

  void _restoreAudio() {
    if (_audioTracks.isEmpty) return;
    final String? wanted = _audioTrackId;
    if (wanted == null) return;
    for (final AudioTrack track in _audioTracks) {
      if (track.id == wanted) {
        unawaited(_player.setAudioTrack(track));
        return;
      }
    }
  }

  void _restoreSubtitleFromOptions(List<VideoSubtitle> subtitles) {
    final String? language = _subtitleLanguage;
    if (language == null) {
      unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
      return;
    }
    for (final VideoSubtitle subtitle in subtitles) {
      if (subtitle.language == language) {
        _applySubtitle(subtitle);
        return;
      }
    }
    _subtitleLanguage = null;
    unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
  }

  Future<void> _waitForDuration() async {
    if (_duration > Duration.zero) return;
    try {
      await _player.stream.duration
          .firstWhere((Duration value) => value > Duration.zero)
          .timeout(const Duration(seconds: 6));
    } on Object {
      // The seek is still attempted; the saved position is kept either way.
    }
  }

  Future<void> _failover() async {
    if (_failoverBusy || !mounted) return;
    _failoverBusy = true;
    try {
      while (mounted) {
        final bool shouldAuto = _playing || !_hasStartedPlayback;
        final Duration keep = _position > const Duration(seconds: 1)
            ? _position
            : Duration.zero;
        if (!_offline &&
            _servers.isNotEmpty &&
            _serverIndex < _serverKeys.length) {
          unawaited(
            ref
                .read(serverScoreBookProvider.notifier)
                .record(_serverKeys[_serverIndex], success: false),
          );
        }

        if (_candidate + 1 < _candidates.length) {
          final int previous = _candidates[_candidate].server;
          _candidate++;
          if (_candidates[_candidate].server != previous) {
            _failedServers.add(previous);
          }
          _switching = true;
          _showPill(AppLocalizations.of(context).switchingServer);
          _refreshSheet();
          final bool opened = await _openCandidate(
            keep: keep > Duration.zero ? keep : null,
            autoplay: shouldAuto,
          );
          if (opened) return;
          continue;
        }

        if (!_refreshedStreams) {
          _refreshedStreams = true;
          _switching = true;
          _showPill(AppLocalizations.of(context).switchingServer);
          try {
            _serversReady = false;
            _resolving = _beginResolve(refresh: true);
            final List<ResolvedServer> resolved = await _resolving!;
            if (!mounted) return;
            if (resolved.isNotEmpty) {
              final List<ResolvedServer> latest = _latestResolved ?? resolved;
              final List<VideoServer> servers = <VideoServer>[
                for (final ResolvedServer server in latest)
                  if (!server.isEmpty) server.toVideoServer(),
              ];
              _servers = _rankServers(servers);
              _failedServers.clear();
              final List<VideoStream> ordered = _ordered(_servers.first);
              _candidates = _buildCandidates(0, _pickInitialStream(ordered));
              _candidate = 0;
              _serversReady = true;
              final bool opened = await _openCandidate(
                keep: keep > Duration.zero ? keep : null,
                autoplay: shouldAuto,
              );
              if (opened) return;
              continue;
            }
            _serversReady = true;
          } on Object {
            // Nothing answered the fresh pass; the fallback paths stay.
          }
        }

        if (!_software) {
          _software = true;
          _switching = true;
          _showPill(AppLocalizations.of(context).switchingServer);
          try {
            await _player.stop();
          } on Object {
            // Already stopped.
          }
          if (!mounted) return;
          final Player? current = _playerInstance;
          if (current == null) return;
          final platform = current.platform;
          if (platform is NativePlayer) {
            unawaited(platform.setProperty('hwdec', 'no'));
          }
          _set(() {
            _video = VideoController(
              current,
              configuration: const VideoControllerConfiguration(
                enableHardwareAcceleration: false,
              ),
            );
          });
          _candidates = _buildCandidates(
            0,
            _candidates.isEmpty ? 0 : _candidates.first.stream,
          );
          _candidate = 0;
          final bool opened = await _openCandidate(
            keep: keep > Duration.zero ? keep : null,
            autoplay: shouldAuto,
          );
          if (opened) return;
          continue;
        }

        _fail(
          classifyPlaybackError(
            online: !ref.read(offlineProvider),
            message: _lastError,
            allServersFailed: true,
          ),
        );
        return;
      }
    } finally {
      _failoverBusy = false;
    }
  }

  void _fail(PlaybackErrorKind kind) {
    if (!mounted) return;
    unawaited(_player.pause());
    unawaited(WakelockPlus.disable());
    _flushWatchStats();
    _statsCounting = false;
    _statsTick = null;
    _set(() {
      _errorKind = kind;
      _switching = false;
      _loading = false;
      _playing = false;
      _buffering = false;
      _overlay = true;
    });
    _refreshSheet();
  }

  void _onError(String message) {
    if (!mounted || _errorKind != null) return;
    _lastError = message;
    // mpv reports warnings (a subtitle file, a decoder hint, one dropped
    // segment) while the picture plays well. Those must never move the user
    // to another server, so a healthy picture ignores them completely.
    if (_ready && !_buffering) return;
    if (_failoverBusy || _switching) return;
    // One error is not proof: give the same candidate a moment to recover.
    _errorFailover?.cancel();
    _errorFailover = Timer(const Duration(milliseconds: 900), () {
      if (!mounted || _ready || _errorKind != null || _failoverBusy) return;
      unawaited(_failover());
    });
  }

  /// Sets the headers mpv sends for the manifest and every request it derives
  /// from it: segments, keys and subtitle files.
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

  void _resetStreamHeaders() {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    platform.setProperty('http-header-fields', '');
    platform.setProperty('user-agent', kSourceUserAgent);
    platform.setProperty('referrer', '');
  }

  /// Loudness normalization and dialogue boost through mpv's audio filters.
  void _applyAudioFilters() {
    final Player? player = _playerInstance;
    if (player == null) return;
    final platform = player.platform;
    if (platform is! NativePlayer) return;
    final PlayerPreferences prefs = _prefs;
    final List<String> filters = <String>[];
    if (prefs.loudnessNormalize) {
      filters.add('loudnorm=I=-16:TP=-1.5:LRA=11');
    }
    if (prefs.dialogueBoost) {
      filters.add('dynaudnorm=f=200:g=15');
    }
    platform.setProperty('af', filters.join(','));
  }

  void _onPosition(Duration value) {
    if (!mounted) return;
    final Duration previous = _position;
    _set(() {
      _position = value;
    });
    if ((value - _lastAdvancePosition).abs() >
        const Duration(milliseconds: 300)) {
      _lastAdvancePosition = value;
      _lastAdvanceAt = DateTime.now();
    }
    if (!_ready &&
        (value > const Duration(milliseconds: 200) || _playing) &&
        _errorKind == null) {
      // A playing stream with a real position is the first frame.
      if (value > Duration.zero) _markReady();
    }
    if (_ready && previous < value) {
      _prefetchNextIfNeeded();
    }
  }

  void _markReady() {
    if (_ready) return;
    _ready = true;
    _loading = false;
    _startupFailovers = 0;
    _errorFailover?.cancel();
    _hasStartedPlayback = true;
    _switching = false;
    _openAttempted = false;
    final int elapsed = _openStopwatch?.elapsedMilliseconds ?? 0;
    _lastStartMs = elapsed;
    if (!_offline && _servers.isNotEmpty && _serverIndex < _serverKeys.length) {
      unawaited(
        ref
            .read(serverScoreBookProvider.notifier)
            .record(_serverKeys[_serverIndex], success: true, startMs: elapsed),
      );
    }
    _progressThrottle.reset();
    _showTitleCardOnce();
    _markLibrary();
    _refreshSheet();
  }

  void _set(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  void _showTitleCardOnce() {
    _titleTimer?.cancel();
    if (!mounted) return;
    setState(() => _showTitleCard = true);
    _titleTimer = Timer(const Duration(milliseconds: 3400), () {
      if (mounted) setState(() => _showTitleCard = false);
    });
  }

  void _prefetchNextIfNeeded() {
    if (_duration <= Duration.zero) return;
    final Duration remaining = _duration - _position;
    if (remaining > nextEpisodeWindow || remaining <= Duration.zero) return;
    final Episode? next = _nextEpisode();
    if (next == null) return;
    if (_prefetchedFor == next.ref.opaque) return;
    _prefetchedFor = next.ref.opaque;
    final nextRef = next.ref;
    unawaited(() async {
      try {
        await ref.read(animeRepositoryProvider).resolvedServers(nextRef);
      } on Object {
        // Prefetch is a best effort; opening the episode resolves again.
      }
    }());
  }

  void _onDuration(Duration value) {
    if (!mounted) return;
    _set(() => _duration = value);
    if (_resumeHandled) return;
    if (value <= Duration.zero) return;
    _resumeHandled = true;
    _applyResume();
  }

  void _applyResume() {
    final WatchProgress? saved = _saved;
    final Duration? target = resumeTarget(
      saved: saved == null ? null : Duration(milliseconds: saved.positionMs),
      duration: _duration,
      enabled: _prefs.resume,
    );
    if (target == null) return;
    unawaited(_player.seek(target));
    _set(() {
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
    _set(() => _playing = value);
    if (value) {
      _stallTimer?.cancel();
      // Playing without buffering is the first frame, even before a position
      // arrives. Without this the spinner stayed on over a working video.
      _stallTimer = Timer(const Duration(milliseconds: 200), () {
        if (mounted && _playing && !_buffering && _errorKind == null) {
          _markReady();
        }
      });
      _syncWakelock();
      _markLibrary();
      _startOverlayTimer();
      _syncStatsClock();
      if (!_ready && _playWatch == null && _openStopwatch != null) {
        _playWatch = _openStopwatch;
      }
    } else {
      _syncStatsClock();
      _syncWakelock();
      unawaited(_saveProgress(force: true));
    }
  }

  Timer? _stallTimer;

  void _onBuffering(bool value) {
    if (!mounted) return;
    _set(() => _buffering = value);
    if (!value && _playing && !_ready && _errorKind == null) _markReady();
    _syncStatsClock();
  }

  void _syncWakelock() {
    if (_playing && _appActive && !_inPip) {
      unawaited(WakelockPlus.enable());
    } else {
      unawaited(WakelockPlus.disable());
    }
  }

  void _syncStatsClock() {
    final bool shouldCount =
        _playing &&
        !_buffering &&
        _errorKind == null &&
        (_appActive || _inPip || _prefs.backgroundAudio);
    if (shouldCount && !_statsCounting) {
      _statsCounting = true;
      _statsTick = DateTime.now();
    } else if (!shouldCount && _statsCounting) {
      _flushWatchStats();
      _statsCounting = false;
      _statsTick = null;
    }
  }

  void _flushWatchStats() {
    if (!_statsCounting || _statsTick == null) return;
    final DateTime now = DateTime.now();
    final int seconds = now.difference(_statsTick!).inSeconds;
    _statsTick = now;
    if (seconds <= 0) return;
    final AnimeSummary? anime = _summary;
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

  void _markLibrary() {
    if (_libraryMarked) return;
    final AnimeSummary? anime = _summary;
    if (anime == null) return;
    _libraryMarked = true;
    unawaited(ref.read(libraryRepositoryProvider).markWatching(anime));
  }

  void _onCompleted() {
    if (!mounted) return;
    _completed = true;
    unawaited(_saveProgress(force: true));
    _syncStatsClock();
    if (_sleepAtEnd) {
      setState(() {
        _sleep = null;
        _sleepAtEnd = false;
      });
      unawaited(_player.pause());
      return;
    }
    final Episode? next = _nextEpisode();
    if (next == null) {
      unawaited(_player.pause());
      return;
    }
    if (_prefs.autoPlayNext) {
      unawaited(_switchEpisode(next));
    } else {
      unawaited(_player.pause());
      _set(() => _position = _duration);
      _showPill(AppLocalizations.of(context).nextEpisodeTitle);
    }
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

  Future<void> _switchEpisode(Episode episode) async {
    if (episode.ref == _episodeRef) return;
    _flushWatchStats();
    _statsCounting = false;
    _statsTick = null;
    await _saveProgress(force: true);
    _stallTimer?.cancel();
    _resumePill = false;
    _saved = ref.read(watchProgressRepositoryProvider).progress(episode.ref);
    _resolving = null;
    _serversReady = false;
    _latestResolved = null;
    _set(() {
      _episodeRef = episode.ref;
      _position = Duration.zero;
      _duration = Duration.zero;
      _buffer = Duration.zero;
      _ready = false;
      _showTitleCard = false;
      _errorKind = null;
      _overlay = true;
      _completed = false;
    });
    unawaited(_loadEpisodes());
    await _loadServers();
    _refreshSheet();
    unawaited(HapticFeedback.selectionClick());
  }

  // -------------------------------------------------------------- progress

  Future<void> _saveProgress({bool force = false}) async {
    if (!mounted) return;
    if (_errorKind != null && _duration <= Duration.zero) return;
    final DateTime now = DateTime.now();
    if (!_progressThrottle.shouldSave(
      position: _position,
      now: now,
      force: force,
    )) {
      return;
    }
    if (_duration == Duration.zero && _position < const Duration(seconds: 2)) {
      return;
    }

    final bool watched = isWatchedAt(position: _position, duration: _duration);
    final AnimeSummary? anime = _summary;
    final Episode? next = _nextEpisode();
    await ref
        .read(watchProgressRepositoryProvider)
        .save(
          WatchProgress(
            animeRef: _animeRef,
            episodeRef: _episodeRef,
            episodeNumber: _episodeNumber,
            positionMs: _position.inMilliseconds,
            durationMs: _duration.inMilliseconds,
            isWatched: watched,
            updatedAt: now,
            animeTitle: anime?.title ?? '',
            coverUrl: anime?.coverUrl ?? '',
            nextEpisodeRef: next?.ref,
            nextEpisodeNumber: next?.number,
          ),
        );

    if (watched && !_watchedMarked) {
      _watchedMarked = true;
      await ref.read(watchProgressRepositoryProvider).markWatched(_episodeRef);
      unawaited(
        ref
            .read(watchStatsRepositoryProvider)
            .markEpisodeWatched(_episodeRef.opaque, day: now),
      );
    }
  }

  // -------------------------------------------------------------- lifecycle

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _appActive = false;
      _syncWakelock();
      _syncStatsClock();
      unawaited(_saveProgress(force: true));
      if (!_inPip && !_prefs.backgroundAudio) {
        if (_playing) unawaited(_player.pause());
      }
      return;
    }
    if (state == AppLifecycleState.inactive) {
      if (_playing &&
          _prefs.autoPip &&
          !_sheetOpen &&
          !_inPip &&
          _errorKind == null) {
        unawaited(_enterPip());
      }
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _appActive = true;
      _inPip = false;
      _enterPlayerChrome();
      _syncWakelock();
      _syncStatsClock();
    }
  }

  // ------------------------------------------------------------------- PiP

  Future<void> _enterPip() async {
    try {
      final Floating floating = Floating();
      if (!await floating.isPipAvailable) return;
      _inPip = true;
      await floating.enable(const ImmediatePiP());
    } on Object {
      // The device does not support PiP.
    }
  }

  // --------------------------------------------------------------- overlay

  bool get _controlsVisible => shouldShowControls(
    overlay: _overlay,
    playing: _playing,
    ready: _ready,
    loading: _loading,
    // Cache buffering while the picture plays is normal, so it must not keep
    // the controls on screen.
    buffering: _buffering && !_playing,
    error: _errorKind != null,
    locked: _locked,
  );

  void _startOverlayTimer() {
    _hideTimer?.cancel();
    if (!_overlay || !_playing || _locked || _errorKind != null) return;
    _hideTimer = Timer(_hideDelay, () {
      if (mounted && _playing && _errorKind == null && !_locked) {
        setState(() => _overlay = false);
      }
    });
  }

  void _toggleOverlay() {
    if (_locked) {
      _showLockHint();
      return;
    }
    if (!_overlay) {
      setState(() => _overlay = true);
      _startOverlayTimer();
      return;
    }
    if (_playing && _errorKind == null && _ready) {
      setState(() => _overlay = false);
    }
  }

  void _showLockHint() {
    _lockTimer?.cancel();
    setState(() => _lockHint = true);
    _lockTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lockHint = false);
    });
  }

  void _showPill(String message) {
    if (!mounted) return;
    _pillTimer?.cancel();
    setState(() => _pill = message);
    _pillTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _pill = null);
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
    if (_playing) {
      unawaited(_player.pause());
    } else {
      unawaited(_player.play());
    }
    _startOverlayTimer();
  }

  void _seekBy(int seconds) {
    if (_duration == Duration.zero) return;
    Duration target = _position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > _duration) target = _duration;
    unawaited(_player.seek(target));
    setState(() => _resumePill = false);
  }

  void _seekTo(Duration target) {
    if (_duration == Duration.zero) return;
    final Duration clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    unawaited(_player.seek(clamped));
    _set(() {
      _position = clamped;
      _resumePill = false;
    });
  }

  void _skipIntro() {
    final Duration target = skipIntroTarget(
      duration: _duration,
      window: _introWindow,
    );
    _seekTo(
      _duration > Duration.zero && target > _duration ? _duration : target,
    );
    _set(() => _introUsed = true);
  }

  void _skipOutro() {
    final Episode? next = _nextEpisode();
    _set(() => _outroUsed = true);
    if (next != null) {
      unawaited(_switchEpisode(next));
    } else {
      _seekTo(_duration);
    }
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

  Future<void> _onDownloadTap(DownloadItem? item) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (item == null) {
      final Episode? episode = _currentEpisode;
      final AnimeSummary? anime = _summary;
      if (episode == null || anime == null) {
        AppToast.warning(
          context,
          l10n.downloadStartFailed,
          placement: AppToastPlacement.top,
        );
        return;
      }
      await downloadEpisodeTap(
        context: context,
        ref: ref,
        anime: anime,
        episodeRef: episode.ref,
        episodeNumber: episode.number,
        episodeTitle: episode.title,
        duration: episode.duration,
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
      title: l10n.downloadEpisodeLine(
        item.episodeNumber,
        item.resolvedQuality ?? item.quality,
      ),
      subtitle: item.anime.title,
      children: <Widget>[
        if (item.status == DownloadStatus.waitingForWifi)
          ListTile(
            leading: const Icon(AppIcons.play, size: 20),
            title: Text(l10n.downloadContinueMobile),
            onTap: () => Navigator.of(context).pop('mobile'),
          )
        else if (item.status == DownloadStatus.paused)
          ListTile(
            leading: const Icon(AppIcons.play, size: 20),
            title: Text(l10n.downloadResume),
            onTap: () => Navigator.of(context).pop('resume'),
          )
        else if (item.status == DownloadStatus.downloading ||
            item.status == DownloadStatus.preparing ||
            item.status == DownloadStatus.queued)
          ListTile(
            leading: const Icon(AppIcons.pause, size: 20),
            title: Text(l10n.downloadPause),
            onTap: () => Navigator.of(context).pop('pause'),
          ),
        if (item.status == DownloadStatus.completed)
          ListTile(
            leading: const Icon(AppIcons.playCircle, size: 20),
            title: Text(l10n.downloadOfflineReady),
            onTap: () => Navigator.of(context).pop('ready'),
          ),
        ListTile(
          leading: Icon(AppIcons.trash, size: 20, color: scheme.error),
          title: Text(
            l10n.downloadCancel,
            style: TextStyle(color: scheme.error),
          ),
          onTap: () => Navigator.of(context).pop('cancel'),
        ),
      ],
    );
    switch (choice) {
      case 'mobile':
        await service.resumeOnMobileData(item.id);
      case 'resume':
        await service.resume(item.id);
      case 'pause':
        await service.pause(item.id);
      case 'cancel':
        await service.cancel(item.id);
      case 'ready':
        if (mounted) {
          AppToast.success(
            context,
            l10n.downloadOfflineReady,
            placement: AppToastPlacement.top,
          );
        }
    }
  }

  // ------------------------------------------------------------ per anime

  void _saveOption(PlayerAnimeOptions next) {
    unawaited(
      ref.read(playerAnimeOptionsProvider.notifier).save(_animeRef, next),
    );
  }

  PlayerAnimeOptions _currentOptions() =>
      ref.read(playerAnimeOptionsProvider.notifier).optionsFor(_animeRef);

  void _setSpeed(double speed) {
    _speed = speed;
    unawaited(_player.setRate(speed));
    _saveOption(_currentOptions().copyWith(speed: speed));
    _set(() {});
    _refreshSheet();
  }

  void _setFit(PlayerFit fit) {
    _fit = fit;
    _saveOption(_currentOptions().copyWith(fit: fit));
    _set(() {});
    _refreshSheet();
  }

  void _cycleFit() {
    _setFit(_fit.next);
    HapticFeedback.selectionClick();
    final AppLocalizations l10n = AppLocalizations.of(context);
    _showPill(_fitLabel(l10n, _fit));
    _startOverlayTimer();
  }

  String _fitLabel(AppLocalizations l10n, PlayerFit fit) => switch (fit) {
    PlayerFit.contain => l10n.fitContain,
    PlayerFit.cover => l10n.fitCover,
    PlayerFit.stretch => l10n.fitStretch,
    PlayerFit.ratio16x9 => l10n.aspect169,
    PlayerFit.ratio4x3 => l10n.aspect43,
  };

  void _toggleAutoQuality(bool on) {
    final PlayerPreferences prefs = _prefs;
    unawaited(
      ref
          .read(playerPreferencesProvider.notifier)
          .update(prefs.copyWith(autoQuality: on)),
    );
    if (on) _chooseAutoQuality();
    _refreshSheet();
  }

  void _chooseAutoQuality() {
    if (_servers.isEmpty) return;
    final List<VideoStream> ordered = _ordered(_servers[_serverIndex]);
    final int index = pickQualityIndex(
      streams: ordered,
      auto: true,
      measuredKbps: _estimateKbps(),
      dataSaver: ref.read(dataSaverActiveProvider),
    );
    if (index < 0) return;
    _switchQualityIndex(index, keepAuto: true);
  }

  void _maybeAdaptQuality() {
    if (!_prefs.autoQuality || _servers.isEmpty || !_playing || !_ready) {
      return;
    }
    if (_buffering || _switching || _duration <= Duration.zero) return;
    final Duration ahead = _buffer - _position;
    if (ahead < const Duration(seconds: 4)) {
      _lowBufferChecks++;
      _highBufferChecks = 0;
      if (_lowBufferChecks >= 2) {
        _lowBufferChecks = 0;
        _stepQuality(down: true);
      }
    } else if (ahead > const Duration(seconds: 20)) {
      _highBufferChecks++;
      _lowBufferChecks = 0;
      if (_highBufferChecks >= 4) {
        _highBufferChecks = 0;
        _stepQuality(down: false);
      }
    } else {
      _lowBufferChecks = 0;
      _highBufferChecks = 0;
    }
  }

  void _stepQuality({required bool down}) {
    final List<VideoStream> ordered = _ordered(_servers[_serverIndex]);
    final List<int> heights = realQualityHeights(ordered);
    if (heights.length < 2) return;
    final int current = _currentStream?.qualityRank ?? 0;
    final int index = heights.indexOf(current);
    if (index < 0) return;
    final int target = down ? index + 1 : index - 1;
    if (target < 0 || target >= heights.length) return;
    _chooseQualityHeight(heights[target], keepAuto: true);
  }

  Future<void> _chooseQualityHeight(int height, {bool keepAuto = false}) async {
    if (_servers.isEmpty) return;
    if (!keepAuto && _prefs.autoQuality) {
      unawaited(
        ref
            .read(playerPreferencesProvider.notifier)
            .update(_prefs.copyWith(autoQuality: false)),
      );
    }
    // A height can live on another mirror; the current one is tried first.
    int server = -1;
    int index = -1;
    for (int pass = 0; pass < 2 && server < 0; pass++) {
      final List<int> order = pass == 0
          ? <int>[_serverIndex]
          : <int>[
              for (int i = 0; i < _servers.length; i++)
                if (i != _serverIndex) i,
            ];
      for (final int candidate in order) {
        if (candidate < 0 || candidate >= _servers.length) continue;
        final List<VideoStream> ordered = _ordered(_servers[candidate]);
        final int found = streamIndexForHeight(ordered, height);
        if (found < 0) continue;
        if (height > 0 && ordered[found].qualityRank != height) continue;
        server = candidate;
        index = found;
        break;
      }
    }
    if (server < 0 || index < 0) return;
    if (server != _serverIndex) _manualServerSelection = true;
    await _switchQualityIndex(index, keepAuto: keepAuto, server: server);
  }

  Future<void> _switchQualityIndex(
    int index, {
    bool keepAuto = false,
    int? server,
  }) async {
    final int target = server ?? _serverIndex;
    if (target < 0 || target >= _servers.length) return;
    final Duration keep = _position;
    final bool shouldPlay = _playing || !_hasStartedPlayback;
    _candidates = _buildCandidates(target, index);
    _candidate = 0;
    _switching = true;
    _refreshSheet();
    final bool opened = await _openCandidate(
      keep: keep > const Duration(seconds: 1) ? keep : null,
      autoplay: shouldPlay,
    );
    if (!opened) {
      _switching = false;
      await _failover();
    }
  }

  Future<void> _chooseServer(int index) async {
    _manualServerSelection = true;
    if (index < 0 || index >= _servers.length) return;
    if (index == _serverIndex && _errorKind == null) return;
    final Duration keep = _position;
    final bool shouldPlay = _playing || !_hasStartedPlayback;
    final List<VideoStream> ordered = _ordered(_servers[index]);
    if (ordered.isEmpty) return;
    final int preferred = _pickInitialStream(ordered);
    _candidates = _buildCandidates(index, preferred);
    _candidate = 0;
    _switching = true;
    _errorKind = null;
    _overlay = true;
    _set(() {
      _errorKind = null;
      _ready = false;
    });
    _refreshSheet();
    final bool opened = await _openCandidate(
      keep: keep > const Duration(seconds: 1) ? keep : null,
      autoplay: shouldPlay,
    );
    if (!opened) {
      _switching = false;
      await _failover();
    }
  }

  // ------------------------------------------------------------- subtitles

  void _applySubtitle(VideoSubtitle subtitle) {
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

  void _setSubtitle(String? language) {
    _subtitleLanguage = language;
    if (language == null) {
      unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
      _saveOption(_currentOptions().copyWith(clearSubtitle: true));
    } else {
      final List<VideoSubtitle> subtitles =
          _currentStream?.subtitles ?? const <VideoSubtitle>[];
      for (final VideoSubtitle subtitle in subtitles) {
        if (subtitle.language == language) {
          _applySubtitle(subtitle);
          break;
        }
      }
      _saveOption(_currentOptions().copyWith(subtitleLanguage: language));
    }
    _set(() {});
    _refreshSheet();
  }

  void _cycleSubtitle() {
    final List<VideoSubtitle> subtitles =
        _currentStream?.subtitles ?? const <VideoSubtitle>[];
    if (subtitles.isEmpty) {
      _showPill(AppLocalizations.of(context).playerNoSubtitles);
      return;
    }
    final int index = subtitles.indexWhere(
      (VideoSubtitle subtitle) => subtitle.language == _subtitleLanguage,
    );
    final int next = index + 1;
    _setSubtitle(next >= subtitles.length ? null : subtitles[next].language);
    final AppLocalizations l10n = AppLocalizations.of(context);
    _showPill(
      next >= subtitles.length
          ? '${l10n.subtitlesTitle}: ${l10n.subtitlesOff}'
          : '${l10n.subtitlesTitle}: ${subtitles[next].language}',
    );
  }

  void _selectAudio(int index) {
    if (index < 0 || index >= _audioTracks.length) return;
    final AudioTrack track = _audioTracks[index];
    _selectedAudioTrack = track;
    _audioTrackId = track.id;
    unawaited(_player.setAudioTrack(track));
    _refreshSheet();
  }

  // -------------------------------------------------------- sheet actions

  List<String> get _audioLabels => <String>[
    for (final AudioTrack track in _audioTracks)
      (track.title ?? track.language ?? '').trim(),
  ];

  int get _audioIndex {
    if (_audioTracks.isEmpty) return 0;
    final String? id = _selectedAudioTrack?.id ?? _audioTrackId;
    final int index = _audioTracks.indexWhere(
      (AudioTrack track) => track.id == id,
    );
    return index < 0 ? 0 : index;
  }

  /// Every real quality any mirror offers, highest first, so the list stays
  /// useful when the current mirror publishes only one label.
  List<int> get _qualityHeights {
    final Set<int> heights = <int>{};
    for (final VideoServer server in _servers) {
      heights.addAll(realQualityHeights(server.streams));
    }
    if (heights.length > 1) heights.remove(0);
    final List<int> sorted = heights.toList()
      ..sort((int a, int b) => b.compareTo(a));
    return sorted;
  }

  void _refreshSheet() {
    if (!mounted) return;
    final PlayerPreferences prefs = _prefs;
    _sheet.value = PlayerSheetSnapshot(
      serverCount: _servers.length,
      serverIndex: _serverIndex,
      serverQualities: <ServerQuality>[
        for (int i = 0; i < _servers.length; i++)
          serverQualityFor(
            ref
                .read(serverScoreBookProvider)
                .scoreFor(i < _serverKeys.length ? _serverKeys[i] : ''),
            recentFailure: _failedServers.contains(i),
          ),
      ],
      serverManual: _manualServerSelection,
      qualityHeights: _qualityHeights,
      selectedHeight: _currentStream?.qualityRank ?? 0,
      autoQuality: prefs.autoQuality,
      subtitles: _currentStream?.subtitles ?? const <VideoSubtitle>[],
      subtitleLanguage: _subtitleLanguage,
      audioLabels: _audioLabels,
      audioIndex: _audioIndex,
      speed: _speed,
      fit: _fit,
      nightWarmth: _nightWarmth,
      autoPlayNext: prefs.autoPlayNext,
      skipIntro: prefs.skipIntro,
      skipOutro: prefs.skipOutro,
      loudnessNormalize: prefs.loudnessNormalize,
      dialogueBoost: prefs.dialogueBoost,
      backgroundAudio: prefs.backgroundAudio,
      rotationLocked: _rotationLocked,
    );
  }

  Future<void> _openSettingsSheet() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    _sheetOpen = true;
    _refreshSheet();
    final PlayerSheetActions actions = PlayerSheetActions(
      onSelectServer: (int index) => unawaited(_chooseServer(index)),
      onSelectQuality: (int height) => unawaited(_chooseQualityHeight(height)),
      onToggleAutoQuality: _toggleAutoQuality,
      onSelectSubtitle: _setSubtitle,
      onSelectAudio: _selectAudio,
      onSpeed: _setSpeed,
      onFit: _setFit,
      onNightWarmth: (double value) {
        _nightWarmth = value;
        final PlayerPreferences prefs = _prefs;
        unawaited(
          ref
              .read(playerPreferencesProvider.notifier)
              .update(prefs.copyWith(nightWarmth: value)),
        );
        _set(() {});
        _refreshSheet();
      },
      onToggleAutoPlayNext: (bool value) => _updatePrefs(
        (PlayerPreferences p) => p.copyWith(autoPlayNext: value),
      ),
      onToggleSkipIntro: (bool value) =>
          _updatePrefs((PlayerPreferences p) => p.copyWith(skipIntro: value)),
      onToggleSkipOutro: (bool value) =>
          _updatePrefs((PlayerPreferences p) => p.copyWith(skipOutro: value)),
      onToggleLoudness: (bool value) {
        _updatePrefs(
          (PlayerPreferences p) => p.copyWith(loudnessNormalize: value),
        );
        _applyAudioFilters();
      },
      onToggleDialogue: (bool value) {
        _updatePrefs((PlayerPreferences p) => p.copyWith(dialogueBoost: value));
        _applyAudioFilters();
      },
      onToggleBackgroundAudio: (bool value) => _updatePrefs(
        (PlayerPreferences p) => p.copyWith(backgroundAudio: value),
      ),
      onToggleRotationLock: (bool value) => _setRotationLock(value),
    );
    await showPlayerSettingsSheet(
      context,
      subtitle: _episodeLine(l10n),
      listenable: _sheet,
      actions: actions,
    );
    _sheetOpen = false;
    if (mounted) _restorePlayerChrome();
  }

  void _updatePrefs(PlayerPreferences Function(PlayerPreferences) change) {
    unawaited(
      ref.read(playerPreferencesProvider.notifier).update(change(_prefs)),
    );
    _refreshSheet();
    if (mounted) setState(() {});
  }

  void _restorePlayerChrome() {
    if (!mounted) return;
    _enterPlayerChrome();
  }

  void _setRotationLock(bool locked) {
    _rotationLocked = locked;
    if (locked) {
      _lockToCurrentOrientation();
    } else {
      unawaited(_chrome.unlockRotation());
    }
    _showPill(
      locked
          ? AppLocalizations.of(context).rotationLockOn
          : AppLocalizations.of(context).rotationLockOff,
    );
    _refreshSheet();
  }

  Future<void> _lockToCurrentOrientation() async {
    DeviceOrientation orientation = DeviceOrientation.landscapeLeft;
    try {
      final int? rotation = await _mediaChannel.invokeMethod<int>(
        'displayRotation',
      );
      if (rotation == 3) orientation = DeviceOrientation.landscapeRight;
    } on Object {
      // Fall back to the primary landscape direction.
    }
    await _chrome.lock(orientation);
  }

  Future<void> _openEpisodesSheet() async {
    _sheetOpen = true;
    await showPlayerEpisodesSheet(
      context,
      episodes: _episodes,
      current: _episodeRef,
      currentNumber: _episodeNumber,
      isMovie: _isMovie,
      onSelect: (Episode episode) => unawaited(_switchEpisode(episode)),
    );
    _sheetOpen = false;
    if (mounted) _restorePlayerChrome();
  }

  Future<void> _openMoreSheet() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    _sheetOpen = true;
    await AppSheets.raw<void>(
      context,
      builder: (BuildContext sheetContext) => _MoreSheet(
        l10n: l10n,
        locked: _locked,
        sleep: _sleep,
        onLock: () {
          Navigator.of(sheetContext).pop();
          _toggleLock();
        },
        onPip: () {
          Navigator.of(sheetContext).pop();
          unawaited(_enterPip());
        },
        onSleep: (Duration? value) {
          Navigator.of(sheetContext).pop();
          _setSleep(value);
        },
        onReport: () {
          Navigator.of(sheetContext).pop();
          unawaited(_openReport());
        },
      ),
    );
    _sheetOpen = false;
    if (mounted) _restorePlayerChrome();
  }

  Future<void> _openReport({PlaybackErrorKind? kind}) async {
    final Episode? episode = _currentEpisode;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ProblemReportType? type = kind == null
        ? null
        : ProblemReportType.playback;
    final int number = episode?.number ?? _episodeNumber;
    await AppSheets.raw<void>(
      context,
      builder: (BuildContext sheetContext) => ProblemReportSheet(
        animeTitle: _summary?.title,
        episodeNumber: number > 0 ? number : null,
        initialType: type,
        initialNote: kind == null ? null : _errorText(l10n, kind),
      ),
    );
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
        unawaited(_player.pause());
        setState(() => _sleep = null);
      }
    });
  }

  void _toggleLock() {
    HapticFeedback.selectionClick();
    setState(() {
      _locked = !_locked;
      _overlay = !_locked;
      _lockHint = false;
    });
    _startOverlayTimer();
  }

  // ---------------------------------------------------------------- screenshot

  Future<void> _takeScreenshot() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (_playerInstance == null || _errorKind != null) return;
    try {
      final Uint8List? bytes = await _player.screenshot(format: 'image/jpeg');
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          AppToast.error(
            context,
            l10n.screenshotFailed,
            placement: AppToastPlacement.top,
          );
        }
        return;
      }
      final String title = sanitizeLibraryName(_summary?.title ?? 'Anilord');
      final int number = _episodeNumber;
      final String stamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String name = number > 0
          ? '${title}_$number.jpg'
          : '${title}_$stamp.jpg';
      final String? path = await const ScreenshotService().saveToGallery(
        bytes,
        fileName: name,
      );
      if (!mounted) return;
      if (path == null) {
        AppToast.error(
          context,
          l10n.screenshotFailed,
          placement: AppToastPlacement.top,
        );
        return;
      }
      AppToast.success(
        context,
        l10n.screenshotSaved,
        actionLabel: l10n.shareAction,
        onAction: () => unawaited(_shareScreenshot(path)),
        placement: AppToastPlacement.top,
      );
    } on Object {
      if (mounted) {
        AppToast.error(
          context,
          l10n.screenshotFailed,
          placement: AppToastPlacement.top,
        );
      }
    }
  }

  Future<void> _shareScreenshot(String path) async {
    try {
      await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(path)]));
    } on Object {
      // Sharing is an extra; the saved file stays in the gallery.
    }
  }

  // --------------------------------------------------------------- gestures

  void _onDoubleTapDown(TapDownDetails details) {
    if (_locked || !_prefs.gestures || !_prefs.doubleTapSeek) return;
    final double width = MediaQuery.sizeOf(context).width;
    _doubleSide = details.localPosition.dx < width / 2 ? -1 : 1;
  }

  void _onDoubleTap() {
    if (_locked || !_prefs.gestures || !_prefs.doubleTapSeek) return;
    final int seconds = _prefs.seekSeconds * _doubleSide;
    _doubleTimer?.cancel();
    _doubleTotal += seconds;
    if (_doubleTotal.sign != _doubleSide.sign) {
      _doubleTotal = seconds;
    }
    _seekBy(seconds);
    HapticFeedback.lightImpact();
    final AppNumbers numbers = appNumbersOf(context);
    setState(() {
      _seekFeedback =
          '${_doubleSide > 0 ? '+' : '−'}${numbers.integer(_doubleTotal.abs())} ${numbers.text('ث')}';
    });
    _doubleTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _doubleTotal = 0;
          _seekFeedback = null;
        });
      }
    });
  }

  void _onVerticalStart(DragStartDetails details) {
    if (_locked ||
        !_prefs.gestures ||
        !_prefs.verticalGestures ||
        _seekFeedback != null) {
      return;
    }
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
            ? AppIcons.speakerSlash
            : (value < 0.5 ? AppIcons.speakerLow : AppIcons.speakerHigh),
        value: value,
      );
    } else {
      final double value = (_brightness + delta).clamp(0.02, 1.0);
      _brightness = value;
      unawaited(_brightnessApi.setApplicationScreenBrightness(value));
      _showLevel(right: false, icon: AppIcons.sun, value: value);
    }
  }

  void _onVerticalEnd(DragEndDetails details) {
    if (_drag == Axis.vertical) _drag = null;
  }

  void _onHorizontalStart(DragStartDetails details) {
    if (_locked || !_prefs.gestures || !_prefs.doubleTapSeek) return;
    _drag = Axis.horizontal;
    _dragStart = details.localPosition;
    _dragStartPosition = _position;
    if (_overlay) setState(() => _overlay = false);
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
    if (mounted) {
      setState(() => _overlay = true);
      _startOverlayTimer();
    }
  }

  void _onLongPress() {
    if (_locked || !_prefs.gestures || !_prefs.longPressBoost) return;
    _boostFrom = _speed;
    _boosting = true;
    unawaited(_player.setRate(boostStepOne));
    HapticFeedback.lightImpact();
    _set(() {});
    _boostTimer?.cancel();
    _boostTimer = Timer(boostSecondStepAfter, () {
      if (!mounted || !_boosting) return;
      unawaited(_player.setRate(boostStepTwo));
      _set(() {});
    });
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (!_boosting) return;
    _boostTimer?.cancel();
    _boosting = false;
    unawaited(_player.setRate(_boostFrom));
    _set(() {});
  }

  void _onScaleStart(ScaleStartDetails details) {
    // Pinch is handled in [_onScaleUpdate].
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_locked || !_prefs.gestures || !_prefs.pinchZoom) return;
    if (details.pointerCount < 2) return;
    if (details.scale > 1.15 && _fit != PlayerFit.cover) {
      _setFit(PlayerFit.cover);
    } else if (details.scale < 0.85 && _fit != PlayerFit.contain) {
      _setFit(PlayerFit.contain);
    }
  }

  // ------------------------------------------------------------------- exit

  Future<void> _leave() async {
    await _saveProgress(force: true);
    _flushWatchStats();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.latest);
    }
  }

  String _episodeLine(AppLocalizations l10n) {
    final int number = _episodeNumber;
    if (_isMovie) return l10n.play;
    if (number <= 0) return l10n.episodesPanelTitle;
    return l10n.episodeBadge(number);
  }

  String _errorText(AppLocalizations l10n, PlaybackErrorKind kind) =>
      switch (kind) {
        PlaybackErrorKind.offline => l10n.playbackErrorOffline,
        PlaybackErrorKind.noLinks => l10n.playbackErrorNoLinks,
        PlaybackErrorKind.geoBlocked => l10n.playbackErrorGeo,
        PlaybackErrorKind.linkExpired => l10n.playbackErrorExpired,
        PlaybackErrorKind.decode => l10n.playbackErrorDecode,
        PlaybackErrorKind.serverFailed => l10n.playbackErrorServer,
      };

  String _format(Duration duration) => appNumbersOf(context).duration(duration);

  // ------------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerPreferences prefs = ref.watch(playerPreferencesProvider);
    final AnimeSummary? summary = ref
        .watch(animeDetailsProvider(_animeRef))
        .asData
        ?.value
        .summary;

    final VideoController? video = _video;
    if (_fatal) return _fatalView(l10n);
    // The engine is still being created: black with the poster and one soft
    // spinner. The failure card must not flash on the way in.
    if (video == null) return _startingView();

    final String animeTitle = _summary?.title ?? summary?.title ?? '';
    final String? episodeTitle = _episodeTitle;
    final int number = _episodeNumber;
    final Episode? next = _nextEpisode();
    final bool nearEnd = shouldShowNextCard(
      position: _position,
      duration: _duration,
      hasNext: next != null,
      dismissed: _nextDismissed,
    );
    final int? creditsStartSeconds = _creditsStart?.inSeconds;
    final bool lastChip =
        !_isMovie &&
        next == null &&
        _episodes.isNotEmpty &&
        _duration > Duration.zero &&
        (_duration - _position) <= nextEpisodeWindow &&
        (_duration - _position) > Duration.zero;
    final bool controls = _controlsVisible;
    final Duration remaining = _duration > _position
        ? _duration - _position
        : Duration.zero;
    final String? poster = _summary?.coverUrl;
    final bool preparing = (_loading || !_ready) && _errorKind == null;

    final Widget videoChild = Video(
      controller: video,
      fit: switch (_fit) {
        PlayerFit.cover => BoxFit.cover,
        PlayerFit.stretch => BoxFit.fill,
        _ => BoxFit.contain,
      },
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
    );

    final Widget fitted = switch (_fit) {
      PlayerFit.ratio16x9 => Center(
        child: AspectRatio(aspectRatio: 16 / 9, child: videoChild),
      ),
      PlayerFit.ratio4x3 => Center(
        child: AspectRatio(aspectRatio: 4 / 3, child: videoChild),
      ),
      _ => videoChild,
    };

    return PopScope(
      canPop: !_locked,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && _locked) {
          _showLockHint();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (poster != null && poster.isNotEmpty)
              EpisodeCover(posterUrl: poster, radius: 0, fadeIn: false)
            else
              const ColoredBox(color: Colors.black),
            AnimatedOpacity(
              opacity: preparing ? 0 : 1,
              duration: const Duration(milliseconds: 320),
              curve: AppCurves.standard,
              child: _nightFilter(_warmFilter(fitted)),
            ),
            _gestureLayer(),
            _preparingView(),
            if (_showTitleCard && _ready && _errorKind == null)
              _titleCard(l10n, animeTitle, episodeTitle, number),
            if (_errorKind != null) _errorView(l10n, _errorKind!),
            if (_locked && _lockHint)
              Center(
                child: _RoundIcon(
                  icon: AppIcons.lockSimple,
                  size: 34,
                  size2: 64,
                  background: false,
                  onPressed: _toggleLock,
                  tooltip: l10n.unlockTooltip,
                ),
              ),
            if (controls && _errorKind == null)
              _overlayView(
                l10n: l10n,
                prefs: prefs,
                animeTitle: animeTitle,
                episodeTitle: episodeTitle,
                number: number,
                next: next,
                nearEnd: nearEnd,
                lastChip: lastChip,
                remaining: remaining,
                creditsStartSeconds: creditsStartSeconds,
              ),
            if (controls && _errorKind != null)
              _errorTopBar(l10n, animeTitle, episodeTitle, number),
            if (!_locked && _errorKind == null) ...<Widget>[
              if (_skipIntroVisible)
                PositionedDirectional(
                  end: AppSpacing.lg,
                  bottom: 104,
                  child: _skipButton(l10n.skipIntro, _skipIntro),
                ),
              if (_skipOutroVisible)
                PositionedDirectional(
                  end: AppSpacing.lg,
                  bottom: 104,
                  child: _skipButton(l10n.skipOutro, _skipOutro),
                ),
              if (nearEnd && next != null)
                PositionedDirectional(
                  end: AppSpacing.lg,
                  bottom: 104,
                  child: _nextCard(l10n, next, remaining, prefs),
                )
              else if (lastChip)
                PositionedDirectional(
                  end: AppSpacing.lg,
                  bottom: 104,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: AppRadii.pillShape,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          AppIcons.checkCircleFill,
                          size: 16,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          l10n.lastEpisode,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (_speed != 1 && !_boosting)
              PositionedDirectional(
                top: 12,
                end: 12,
                child: _badge(_speedLabel(_speed)),
              ),
            if (_boosting)
              PositionedDirectional(
                top: 12,
                end: 12,
                child: _badge('${_speedLabel(_boostRate())} ⏩'),
              ),
            if (_pill != null) _pillWidget(_pill!),
            if (_levelShown) _levelIndicator(),
            if (_seekPreview != null) _seekPreviewView(),
            if (_seekFeedback != null) _seekFeedbackView(),
            if (_resumePill && _resumeTarget != null)
              _resumeView(_resumeTarget!, l10n),
          ],
        ),
      ),
    );
  }

  Widget _nightFilter(Widget child) => _warmFilter(child);

  Widget _warmFilter(Widget child) {
    final double w = _nightWarmth.clamp(0.0, 1.0);
    if (w <= 0.01) return child;
    final double blue = 1 - 0.45 * w;
    final double green = 1 - 0.12 * w;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(<double>[
        1,
        0,
        0,
        0,
        12 * w,
        0,
        green,
        0,
        0,
        0,
        0,
        0,
        blue,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: child,
    );
  }

  double _boostRate() =>
      _boosting && _boostTimer != null && !_boostTimer!.isActive
      ? boostStepTwo
      : boostStepOne;

  Widget _gestureLayer() {
    return Positioned.fill(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleOverlay,
          onDoubleTapDown: _onDoubleTapDown,
          onDoubleTap: _onDoubleTap,
          onLongPress: _onLongPress,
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

  /// A scrim over the poster while the stream prepares. It fades away under
  /// the first frame, so the picture never pops in. The only spinner on
  /// screen is the one inside the center control.
  Widget _preparingView() {
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: (_loading || !_ready) && _errorKind == null ? 1 : 0,
          duration: const Duration(milliseconds: 320),
          curve: AppCurves.standard,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.black.withValues(alpha: 0.55),
                  Colors.black.withValues(alpha: 0.75),
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  /// The first frame while the engine starts: black, the poster and one soft
  /// spinner. No text and no failure card.
  Widget _startingView() {
    final String? poster = _launch?.anime.coverUrl;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (poster != null && poster.isNotEmpty)
            Opacity(
              opacity: 0.45,
              child: EpisodeCover(
                posterUrl: poster,
                radius: 0,
                fadeIn: false,
              ),
            ),
          const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _titleCard(
    AppLocalizations l10n,
    String animeTitle,
    String? episodeTitle,
    int number,
  ) {
    return IgnorePointer(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 400),
          builder: (BuildContext context, double value, Widget? child) =>
              Opacity(opacity: value, child: child),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: AppRadii.largeShape,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (animeTitle.isNotEmpty)
                  Text(
                    animeTitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  <String?>[
                        _isMovie ? l10n.play : _episodeLine(l10n),
                        episodeTitle,
                      ]
                      .whereType<String>()
                      .where((String s) => s.isNotEmpty)
                      .join(' · '),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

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
                  AppIcons.warningCircle,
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
                        setState(() => _fatal = false);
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

  Widget _errorView(AppLocalizations l10n, PlaybackErrorKind kind) {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.62)),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  PlayerCenterControl(
                    state: PlayerCenterState.failure,
                    onTap: _retry,
                    tooltip: l10n.retry,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _errorText(l10n, kind),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: _retry,
                        icon: const Icon(AppIcons.arrowClockwise, size: 18),
                        label: Text(l10n.retry),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => unawaited(_openReport(kind: kind)),
                        icon: const Icon(AppIcons.flag, size: 18),
                        label: Text(l10n.reportProblemAction),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white30),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _retry() async {
    _software = false;
    _candidate = 0;
    _refreshedStreams = false;
    _errorKind = null;
    await _loadServers();
  }

  Widget _errorTopBar(
    AppLocalizations l10n,
    String animeTitle,
    String? episodeTitle,
    int number,
  ) {
    return SafeArea(
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: _RoundIcon(
            icon: Directionality.of(context) == TextDirection.rtl
                ? AppIcons.arrowRight
                : AppIcons.arrowLeft,
            onPressed: _leave,
            tooltip: l10n.backLabel,
            background: false,
          ),
        ),
      ),
    );
  }

  Widget _overlayView({
    required AppLocalizations l10n,
    required PlayerPreferences prefs,
    required String animeTitle,
    required String? episodeTitle,
    required int number,
    required Episode? next,
    required bool nearEnd,
    required bool lastChip,
    required Duration remaining,
    required int? creditsStartSeconds,
  }) {
    final ThemeData theme = Theme.of(context);
    final bool show = _overlay || !_playing || !_ready || _buffering;
    final bool visible = show || _errorKind != null;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        curve: AppCurves.standard,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const _Scrim(alignment: Alignment.topCenter),
            const _Scrim(alignment: Alignment.bottomCenter),
            SafeArea(
              child: Column(
                children: <Widget>[
                  _topBar(
                    l10n: l10n,
                    theme: theme,
                    animeTitle: animeTitle,
                    episodeTitle: episodeTitle,
                    number: number,
                  ),
                  Expanded(
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          _centerButton(
                            icon: AppIcons.arrowCounterClockwise,
                            size: 26,
                            tooltip: l10n.seekBackSeconds(prefs.seekSeconds),
                            onPressed: () => _seekBy(-prefs.seekSeconds),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          _playButton(
                            l10n,
                            loading:
                                _switching ||
                                !_ready ||
                                (_buffering && !_playing),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          _centerButton(
                            icon: AppIcons.arrowClockwise,
                            size: 26,
                            tooltip: l10n.seekForwardSeconds(prefs.seekSeconds),
                            onPressed: () => _seekBy(prefs.seekSeconds),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _bottomBar(
                    l10n: l10n,
                    prefs: prefs,
                    theme: theme,
                    remaining: remaining,
                    creditsStartSeconds: creditsStartSeconds,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _skipIntroVisible => shouldOfferSkipIntro(
    enabled: _prefs.skipIntro,
    isMovie: _isMovie,
    used: _introUsed,
    position: _position,
    window: _introWindow,
  );

  bool get _skipOutroVisible => shouldOfferSkipOutro(
    enabled: _prefs.skipOutro,
    isMovie: _isMovie,
    used: _outroUsed,
    position: _position,
    duration: _duration,
  );

  Widget _topBar({
    required AppLocalizations l10n,
    required ThemeData theme,
    required String animeTitle,
    required String? episodeTitle,
    required int number,
  }) {
    final AppNumbers numbers = appNumbersOf(context);
    final String episodeLine = <String?>[
      _isMovie ? null : _episodeLine(l10n),
      episodeTitle,
    ].whereType<String>().where((String s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.sm,
        AppSpacing.xxs,
        AppSpacing.sm,
        AppSpacing.xxs,
      ),
      child: Row(
        children: <Widget>[
          _RoundIcon(
            icon: Directionality.of(context) == TextDirection.rtl
                ? AppIcons.arrowRight
                : AppIcons.arrowLeft,
            onPressed: _leave,
            tooltip: l10n.backLabel,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (animeTitle.isNotEmpty)
                  Text(
                    animeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                Text(
                  episodeLine.isEmpty ? l10n.play : episodeLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                numbers.clock(_now),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              if (_battery != null) ...<Widget>[
                const SizedBox(width: AppSpacing.xxs),
                const Icon(
                  AppIcons.batteryCharging,
                  size: 14,
                  color: Colors.white70,
                ),
                Text(
                  numbers.text('$_battery%'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white70,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ],
          ),
          _downloadButton(l10n),
          _RoundIcon(
            icon: AppIcons.subtitles,
            onPressed: _cycleSubtitle,
            tooltip: l10n.subtitlesTitle,
          ),
          _RoundIcon(
            icon: AppIcons.gearSix,
            onPressed: () => unawaited(_openSettingsSheet()),
            tooltip: l10n.settingsTooltip,
          ),
        ],
      ),
    );
  }

  Widget _playButton(AppLocalizations l10n, {required bool loading}) {
    return PlayerCenterControl(
      state: loading
          ? PlayerCenterState.loading
          : (_playing ? PlayerCenterState.pause : PlayerCenterState.play),
      onTap: _togglePlay,
      tooltip: _playing ? l10n.pause : l10n.play,
    );
  }

  Widget _centerButton({
    required IconData icon,
    required double size,
    required String tooltip,
    required VoidCallback onPressed,
    bool enabled = true,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: IconButton(
        onPressed: enabled ? onPressed : null,
        tooltip: tooltip,
        iconSize: size,
        color: Colors.white,
        icon: Icon(icon),
      ),
    );
  }

  Widget _bottomBar({
    required AppLocalizations l10n,
    required PlayerPreferences prefs,
    required ThemeData theme,
    required Duration remaining,
    required int? creditsStartSeconds,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle timeStyle = theme.textTheme.labelMedium!.copyWith(
      color: Colors.white,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final int? introStart = _introWindow?.start.inSeconds;
    final int? introEnd = _introWindow?.end.inSeconds;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        0,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(_format(_position), style: timeStyle),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: _SeekBar(
                  position: _position,
                  duration: _duration,
                  buffer: _buffer,
                  activeColor: scheme.primary,
                  introStartSeconds: introStart,
                  introEndSeconds: introEnd,
                  onSeek: _seekTo,
                  bubbleBuilder: _format,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '-${_format(remaining)}',
                style: timeStyle.copyWith(color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // One tidy row: the quality is named, then the tools sit at even
          // distance so nothing is hidden in a sideways scroll.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _qualityButton(l10n),
              _toolButton(
                icon: AppIcons.rows,
                tooltip: l10n.episodesTooltip,
                onPressed: () => unawaited(_openEpisodesSheet()),
              ),
              _toolButton(
                icon: AppIcons.skipForward,
                tooltip: l10n.nextEpisode,
                onPressed: _nextEpisode() == null
                    ? null
                    : () => unawaited(_switchEpisode(_nextEpisode()!)),
              ),
              _toolButton(
                icon: AppIcons.gauge,
                tooltip: l10n.speedTitle,
                label: _speedLabel(_speed),
                onPressed: () => unawaited(_openSettingsSheet()),
              ),
              _toolButton(
                icon: AppIcons.crop,
                tooltip: l10n.aspectTooltip,
                onPressed: _cycleFit,
              ),
              _toolButton(
                icon: AppIcons.lockSimple,
                tooltip: _rotationLocked
                    ? l10n.rotationLockOff
                    : l10n.rotationLockOn,
                active: _rotationLocked,
                onPressed: () => _setRotationLock(!_rotationLocked),
              ),
              _toolButton(
                icon: AppIcons.camera,
                tooltip: l10n.screenshotTooltip,
                onPressed: () => unawaited(_takeScreenshot()),
              ),
              _toolButton(
                icon: AppIcons.dotsThreeVertical,
                tooltip: l10n.moreTooltip,
                onPressed: () => unawaited(_openMoreSheet()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The quality in use, one tap away from the quality list.
  Widget _qualityButton(AppLocalizations l10n) {
    final int rank = _currentStream?.qualityRank ?? 0;
    final String label = _prefs.autoQuality || rank <= 0
        ? l10n.qualityAuto
        : qualityLabel(rank);
    return _toolButton(
      icon: AppIcons.television,
      tooltip: l10n.qualityTitle,
      label: label,
      onPressed: () => unawaited(_openSettingsSheet()),
    );
  }

  Widget _toolButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    String? label,
    bool active = false,
  }) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xxs),
      child: InkWell(
        onTap: onPressed,
        borderRadius: AppRadii.pillShape,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 20,
                color: onPressed == null
                    ? Colors.white30
                    : (active ? theme.colorScheme.primary : Colors.white),
              ),
              if (label != null) ...<Widget>[
                const SizedBox(width: 4),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _downloadButton(AppLocalizations l10n) {
    final DownloadItem? item = _downloadItem;
    return SizedBox(
      width: 40,
      height: 40,
      child: Center(
        child: DownloadStateIcon(
          item: item,
          size: 30,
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
          onIdle: () => unawaited(_onDownloadTap(null)),
          onTap: () => unawaited(_onDownloadTap(item)),
          onRetry: () => unawaited(_onDownloadTap(item)),
          onLongPress: () {
            final Episode? episode = _currentEpisode;
            final AnimeSummary? anime = _summary;
            if (episode == null || anime == null) return;
            unawaited(
              downloadEpisodeOptions(
                context: context,
                ref: ref,
                anime: anime,
                episodeRef: episode.ref,
                episodeNumber: episode.number,
                episodeTitle: episode.title,
                duration: episode.duration,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _skipButton(String label, VoidCallback onPressed) {
    final ThemeData theme = Theme.of(context);
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.55),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pillShape),
        textStyle: theme.textTheme.labelMedium,
      ),
      icon: const Icon(AppIcons.fastForward, size: 16),
      label: Text(label),
    );
  }

  Widget _nextCard(
    AppLocalizations l10n,
    Episode next,
    Duration remaining,
    PlayerPreferences prefs,
  ) {
    final ThemeData theme = Theme.of(context);
    final String? image = next.thumbnailUrl;
    final int seconds = nextEpisodeCountdown(
      position: _position,
      duration: _duration,
    );
    return Container(
      width: 250,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: AppRadii.largeShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: AppRadii.smallShape,
                child: SizedBox(
                  width: 64,
                  height: 36,
                  child: EpisodeCover(
                    episodeUrl: image,
                    wideUrl: _summary?.bannerUrl,
                    posterUrl: _summary?.coverUrl,
                    sourceId: _summary?.ref.sourceId,
                    animeKey: _summary?.ref.key,
                    radius: AppRadii.small,
                    width: 64,
                    height: 36,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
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
                      l10n.episodeBadge(next.number),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (prefs.autoPlayNext)
                Text(
                  l10n.nextCardStartsIn(seconds),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white70,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: () => unawaited(_switchEpisode(next)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: EdgeInsets.zero,
                    textStyle: theme.textTheme.labelMedium,
                  ),
                  child: Text(l10n.skipAction),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _nextDismissed = true),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: EdgeInsets.zero,
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white30),
                    textStyle: theme.textTheme.labelSmall,
                  ),
                  child: Text(l10n.cancel),
                ),
              ),
            ],
          ),
        ],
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
          children: <Widget>[
            const Icon(
              AppIcons.clockCounterClockwise,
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

  Widget _pillWidget(String message) {
    final ThemeData theme = Theme.of(context);
    return Positioned(
      top: 28,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.65),
              borderRadius: AppRadii.pillShape,
            ),
            child: Text(
              message,
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String label) {
    final ThemeData theme = Theme.of(context);
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: AppRadii.pillShape,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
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
        child: IgnorePointer(
          child: Container(
            width: 46,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: AppRadii.pillShape,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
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
                  appNumbersOf(context).integer(_levelValue * 100),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _seekPreviewView() {
    final ThemeData theme = Theme.of(context);
    final Duration target = _seekPreview!;
    final int delta = (target - _position).inSeconds;
    return IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.65),
            borderRadius: AppRadii.largeShape,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '${delta >= 0 ? '+' : '−'}${_format(Duration(seconds: delta.abs()))}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _format(target),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white70,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _seekFeedbackView() {
    final ThemeData theme = Theme.of(context);
    final bool right = _doubleSide > 0;
    return Positioned(
      top: 0,
      bottom: 0,
      left: right ? null : 40,
      right: right ? 40 : null,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: AppRadii.pillShape,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  right
                      ? AppIcons.arrowClockwise
                      : AppIcons.arrowCounterClockwise,
                  size: 18,
                  color: Colors.white,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  _seekFeedback!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _speedLabel(double value) {
    final AppNumbers numbers = appNumbersOf(context);
    final String raw = value.toString();
    final String trimmed = raw.endsWith('.0')
        ? raw.substring(0, raw.length - 2)
        : raw;
    final String label = value == value.roundToDouble()
        ? numbers.decimal(value)
        : numbers.text(trimmed);
    return '$label×';
  }
}

class _MoreSheet extends StatelessWidget {
  const _MoreSheet({
    required this.l10n,
    required this.locked,
    required this.sleep,
    required this.onLock,
    required this.onPip,
    required this.onSleep,
    required this.onReport,
  });

  final AppLocalizations l10n;
  final bool locked;
  final Duration? sleep;
  final VoidCallback onLock;
  final VoidCallback onPip;
  final ValueChanged<Duration?> onSleep;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(top: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.28),
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xs,
                ),
                child: Text(
                  l10n.moreTooltip,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ListTile(
                leading: Icon(locked ? AppIcons.lockSimple : AppIcons.lock),
                title: Text(locked ? l10n.unlockTooltip : l10n.lockTooltip),
                onTap: onLock,
              ),
              ListTile(
                leading: const Icon(AppIcons.pictureInpicture),
                title: Text(l10n.pipTooltip),
                onTap: onPip,
              ),
              ListTile(
                leading: const Icon(AppIcons.flag),
                title: Text(l10n.reportProblemAction),
                onTap: onReport,
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.xxs,
                ),
                child: Text(
                  l10n.sleepTimerTitle,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.lg,
                    ),
                    child: ChoiceChip(
                      label: Text(l10n.sleepOff),
                      selected: sleep == null,
                      onSelected: (_) => onSleep(null),
                    ),
                  ),
                  for (final int minutes in const <int>[15, 30, 45, 60])
                    ChoiceChip(
                      label: Text(l10n.sleepMinutes(minutes)),
                      selected: sleep == Duration(minutes: minutes),
                      onSelected: (_) => onSleep(Duration(minutes: minutes)),
                    ),
                  ChoiceChip(
                    label: Text(l10n.sleepEndOfEpisode),
                    selected: sleep == Duration.zero,
                    onSelected: (_) => onSleep(Duration.zero),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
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
          height: 150,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: <Color>[
                Colors.black.withValues(alpha: 0.7),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.background = true,
    this.size = 22,
    this.size2,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final bool background;
  final double size;
  final double? size2;

  @override
  Widget build(BuildContext context) {
    final Widget button = IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      iconSize: size2 ?? size,
      icon: Icon(icon, color: Colors.white),
    );

    if (!background) return button;
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: button,
    );
  }
}

/// The thin seek bar: buffer range, intro marker, drag bubble and a thumb.
class _SeekBar extends StatefulWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.buffer,
    required this.activeColor,
    required this.onSeek,
    required this.bubbleBuilder,
    this.introStartSeconds,
    this.introEndSeconds,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;
  final Color activeColor;
  final ValueChanged<Duration> onSeek;
  final String Function(Duration value) bubbleBuilder;
  final int? introStartSeconds;
  final int? introEndSeconds;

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

        void seek() {
          final Duration target = Duration(
            milliseconds: (widget.duration.inMilliseconds * _fraction).round(),
          );
          widget.onSeek(target);
        }

        final int? start = widget.introStartSeconds;
        final int? end = widget.introEndSeconds;
        double? introLeft;
        double? introWidth;
        if (start != null &&
            end != null &&
            end > start &&
            widget.duration.inMilliseconds > 0) {
          introLeft = start / widget.duration.inSeconds;
          introWidth = (end - start) / widget.duration.inSeconds;
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (DragStartDetails details) =>
              _update(details.localPosition, width),
          onHorizontalDragUpdate: (DragUpdateDetails details) =>
              _update(details.localPosition, width),
          onHorizontalDragEnd: (DragEndDetails details) {
            seek();
            setState(() => _dragging = false);
          },
          onTapDown: (TapDownDetails details) =>
              _update(details.localPosition, width),
          onTapUp: (TapUpDetails details) {
            seek();
            setState(() => _dragging = false);
          },
          child: SizedBox(
            height: 32,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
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
                if (introLeft != null && introWidth != null)
                  Positioned(
                    left: (introLeft * width).clamp(0.0, width),
                    width: (introWidth * width).clamp(2.0, width),
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.4),
                        borderRadius: AppRadii.pillShape,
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
                        borderRadius: AppRadii.smallShape,
                      ),
                      child: Text(
                        widget.bubbleBuilder(shown),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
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
