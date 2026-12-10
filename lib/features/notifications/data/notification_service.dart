import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';

/// Shows the two kinds of episode notification and turns a tap into a route.
///
/// The channel names are passed in at start-up so they follow the app language.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// The monochrome silhouette generated from the logo.
  static const String smallIcon = 'ic_stat_anilord';
  static const String episodesChannelId = 'new_episodes';

  /// A new id on purpose: Android never raises the importance of an existing
  /// channel, so library alerts get a fresh, high-importance one.
  static const String libraryChannelId = 'library_episode_alerts';
  static const String downloadsChannelId = 'downloads';
  static const String updatesChannelId = 'app_updates';

  /// Every episode card shares one group, so the shade can fold them and show
  /// the summary below them.
  static const String episodeGroupKey = 'anilord_episodes';
  static const int summaryNotificationId = 9100;
  static const int testNotificationId = 9110;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  String _episodesChannelName = '';
  String _libraryChannelName = '';
  String _downloadsChannelName = '';
  String _updatesChannelName = '';
  bool _ready = false;
  Future<bool>? _permission;

  bool get isReady => _ready;

  Future<void> initialize({
    required String episodesChannelName,
    required String libraryChannelName,
    String downloadsChannelName = '',
    String updatesChannelName = '',
  }) async {
    _episodesChannelName = episodesChannelName;
    _libraryChannelName = libraryChannelName;
    _downloadsChannelName = downloadsChannelName;
    _updatesChannelName = updatesChannelName;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(smallIcon),
      ),
      onDidReceiveNotificationResponse: _handleResponse,
    );

    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        episodesChannelId,
        episodesChannelName,
        importance: Importance.defaultImportance,
      ),
    );
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        libraryChannelId,
        libraryChannelName,
        importance: Importance.max,
        playSound: true,
      ),
    );
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        downloadsChannelId,
        _downloadsChannelName,
        importance: Importance.low,
        showBadge: false,
      ),
    );
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        updatesChannelId,
        _updatesChannelName.isEmpty ? _episodesChannelName : _updatesChannelName,
        importance: Importance.defaultImportance,
      ),
    );
    _ready = true;
  }

  /// The ongoing progress of one episode.
  ///
  /// The two actions are always there: pause (or resume, once paused) and
  /// cancel. They carry the download id in the payload and are handled by the
  /// running downloader, so they never need a screen.
  Future<void> showDownloadProgress({
    required int id,
    required String downloadId,
    required String title,
    required String body,
    required int progress,
    String coverUrl = '',
    bool paused = false,
    String pauseLabel = '',
    String resumeLabel = '',
    String cancelLabel = '',
  }) async {
    if (!await _ensureReady()) {
      // The hidden log says why a running download has no card in the shade.
      DiagnosticsLog.instance.event('notify', 'progress dropped: not allowed');
      return;
    }
    final String? cover = await _coverFile(coverUrl);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{
          'r': '/downloads',
          'id': downloadId,
        }),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            downloadsChannelId,
            _downloadsChannelName,
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            ongoing: !paused,
            autoCancel: paused,
            showProgress: !paused,
            indeterminate: paused,
            maxProgress: 100,
            progress: progress.clamp(0, 100),
            color: const Color(0xFFF50417),
            actions: _downloadActions(
              downloadId: downloadId,
              paused: paused,
              pauseLabel: pauseLabel,
              resumeLabel: resumeLabel,
              cancelLabel: cancelLabel,
            ),
          ),
        ),
      );
    } on Object {
      // Progress is a convenience; the page stays authoritative.
    }
  }

  /// A download that failed, with the one action that can help.
  Future<void> showDownloadFailed({
    required int id,
    required String downloadId,
    required String title,
    required String body,
    String coverUrl = '',
    String retryLabel = '',
    String cancelLabel = '',
  }) async {
    if (!await _ensureReady()) return;
    final String? cover = await _coverFile(coverUrl);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{
          'r': '/downloads',
          'id': downloadId,
        }),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            downloadsChannelId,
            _downloadsChannelName,
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            onlyAlertOnce: true,
            autoCancel: true,
            color: const Color(0xFFF50417),
            actions: <AndroidNotificationAction>[
              if (retryLabel.isNotEmpty)
                AndroidNotificationAction(
                  'retry:$downloadId',
                  retryLabel,
                  showsUserInterface: true,
                  cancelNotification: false,
                ),
              if (cancelLabel.isNotEmpty)
                AndroidNotificationAction(
                  'cancel:$downloadId',
                  cancelLabel,
                  showsUserInterface: true,
                  cancelNotification: true,
                ),
            ],
          ),
        ),
      );
    } on Object {
      // The page still shows the failure.
    }
  }

  /// One summary line for everything downloading at once.
  Future<void> showDownloadSummary({
    required int id,
    required String title,
    required List<String> lines,
    required int progress,
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: lines.isEmpty ? null : lines.join(' • '),
        payload: jsonEncode(<String, String>{'r': '/downloads'}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            downloadsChannelId,
            _downloadsChannelName,
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            ongoing: true,
            autoCancel: false,
            groupKey: downloadsChannelId,
            showProgress: progress >= 0,
            maxProgress: 100,
            progress: progress.clamp(0, 100),
            styleInformation: InboxStyleInformation(lines, contentTitle: title),
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object {
      // The page stays authoritative.
    }
  }

  List<AndroidNotificationAction> _downloadActions({
    required String downloadId,
    required bool paused,
    required String pauseLabel,
    required String resumeLabel,
    required String cancelLabel,
  }) {
    return <AndroidNotificationAction>[
      if (paused && resumeLabel.isNotEmpty)
        AndroidNotificationAction(
          'resume:$downloadId',
          resumeLabel,
          showsUserInterface: true,
          cancelNotification: false,
        )
      else if (!paused && pauseLabel.isNotEmpty)
        AndroidNotificationAction(
          'pause:$downloadId',
          pauseLabel,
          showsUserInterface: true,
          cancelNotification: false,
        ),
      if (cancelLabel.isNotEmpty)
        AndroidNotificationAction(
          'cancel:$downloadId',
          cancelLabel,
          showsUserInterface: true,
          cancelNotification: true,
        ),
    ];
  }

  /// A finished download, or a download that could not finish.
  Future<void> showDownloadComplete({
    required int id,
    required String title,
    required String body,
    String coverUrl = '',
    String route = '/downloads',
  }) async {
    if (!await _ensureReady()) return;
    final String? cover = await _coverFile(coverUrl);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            downloadsChannelId,
            _downloadsChannelName,
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            autoCancel: true,
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object {
      // The completion still shows on the page.
    }
  }

  Future<void> cancelDownload(int id) async {
    try {
      await _plugin.cancel(id: id);
    } on Object {
      // The notification may already be gone.
    }
  }

  /// Whether the system will actually show a notification right now: the
  /// permission, the channel and the app's own switch all have to agree.
  Future<bool> areEnabled() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return _ready;
      return await android.areNotificationsEnabled() ?? _ready;
    } on Object {
      return _ready;
    }
  }

  /// A notification is dropped only when the system itself refuses it.
  ///
  /// The switch is re-read instead of being remembered: a user who turns the
  /// permission on in the system settings gets the very next card, without a
  /// restart. Android silently refuses a second runtime request, so asking
  /// again never opens a dialog the user has already answered.
  Future<bool> _ensureReady() async {
    if (_ready) return true;
    if (await areEnabled()) {
      _ready = true;
      return true;
    }
    return false;
  }

  /// Asks for the Android 13+ permission. Older devices answer yes.
  ///
  /// The answer is kept for the session: Android shows its dialog once, and a
  /// second call would only return the stored answer anyway.
  Future<bool> requestPermission() {
    // A granted answer is final for the session; a refusal is asked again the
    // next time something needs the shade, because the user may have changed
    // their mind in the system settings since.
    final Future<bool>? asked = _permission;
    if (asked != null) return asked;
    final Future<bool> next = _askPermission();
    _permission = next;
    unawaited(
      next.then((bool granted) {
        if (!granted) _permission = null;
      }),
    );
    return next;
  }

  Future<bool> _askPermission() async {
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return true;
      final bool granted =
          await android.requestNotificationsPermission() ??
          await android.areNotificationsEnabled() ??
          false;
      if (granted) _ready = true;
      DiagnosticsLog.instance.event('notify', 'permission granted=$granted');
      return granted;
    } on Object catch (error, stack) {
      // Fall back to what the system currently allows.
      DiagnosticsLog.instance.error('notify', error, stack);
      return areEnabled();
    }
  }

  /// Reads the notification that launched the app, if any.
  Future<void> consumeLaunch() async {
    try {
      final NotificationAppLaunchDetails? details = await _plugin
          .getNotificationAppLaunchDetails();
      if (details != null && details.didNotificationLaunchApp) {
        _handlePayload(details.notificationResponse?.payload);
      }
    } on Object {
      // A missing launch detail simply means the app was opened by the user.
    }
  }

  /// One new episode: the small cover and the anime name for the regular
  /// channel, the big cover and a «شاهد الآن» action for the library one.
  Future<void> showEpisodeAlert({
    required int id,
    required String title,
    required String body,
    required String coverUrl,
    required String route,
    required bool fromLibrary,
    String actionLabel = '',
  }) async {
    if (!await _ensureReady()) {
      DiagnosticsLog.instance.event('notify', 'episode dropped: not allowed');
      return;
    }
    final String? cover = await _coverFile(coverUrl);
    final AndroidBitmap<Object>? bitmap = cover == null
        ? null
        : FilePathAndroidBitmap(cover);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            fromLibrary ? libraryChannelId : episodesChannelId,
            fromLibrary ? _libraryChannelName : _episodesChannelName,
            importance: fromLibrary
                ? Importance.max
                : Importance.defaultImportance,
            priority: fromLibrary ? Priority.high : Priority.defaultPriority,
            groupKey: episodeGroupKey,
            autoCancel: true,
            styleInformation: fromLibrary && bitmap != null
                ? BigPictureStyleInformation(
                    bitmap,
                    contentTitle: title,
                    summaryText: body,
                    showBigPictureWhenCollapsed: true,
                  )
                : null,
            largeIcon: bitmap,
            color: const Color(0xFFF50417),
            actions: fromLibrary && actionLabel.isNotEmpty
                ? <AndroidNotificationAction>[
                    AndroidNotificationAction(
                      'open',
                      actionLabel,
                      showsUserInterface: true,
                      cancelNotification: true,
                    ),
                  ]
                : null,
          ),
        ),
      );
    } on Object catch (error, stack) {
      // A missing image or a refused card never blocks the check.
      DiagnosticsLog.instance.error('notify', error, stack);
    }
  }

  /// The one summary under the episode cards; the overflow lives here.
  Future<void> showGroupSummary({
    required String title,
    required List<String> lines,
    required String route,
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: summaryNotificationId,
        title: title,
        body: lines.isEmpty ? null : lines.join(' • '),
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            episodesChannelId,
            _episodesChannelName,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            groupKey: episodeGroupKey,
            setAsGroupSummary: true,
            autoCancel: true,
            styleInformation: InboxStyleInformation(
              lines,
              contentTitle: title,
            ),
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
    }
  }

  /// A card the reader asks for, to prove the shade works.
  Future<void> showTest({
    required String title,
    required String body,
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: testNotificationId,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': '/settings'}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            episodesChannelId,
            _episodesChannelName,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            autoCancel: true,
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
    }
  }

  /// A new app build is available; tapping opens the About page.
  Future<void> showUpdateAvailable({
    required String title,
    required String body,
    String route = '/settings/about',
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: 9010,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            updatesChannelId,
            _updatesChannelName.isEmpty
                ? _episodesChannelName
                : _updatesChannelName,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            autoCancel: true,
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object {
      // The in-app card still announces it.
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on Object {
      // Nothing was shown.
    }
  }

  /// A tap opens the route it names; an action button is handed to the
  /// downloader, which owns the task. Actions ask for the interface, so the
  /// app is running (or comes back) when the handler runs.
  void _handleResponse(NotificationResponse response) {
    final String? actionId = response.actionId;
    if (actionId != null && actionId.contains(':')) {
      final int split = actionId.indexOf(':');
      final String verb = actionId.substring(0, split);
      final String downloadId = actionId.substring(split + 1);
      final DownloadNotificationAction? action = switch (verb) {
        'pause' => DownloadNotificationAction.pause,
        'resume' || 'retry' => DownloadNotificationAction.resume,
        'cancel' => DownloadNotificationAction.cancel,
        _ => null,
      };
      if (action != null && downloadId.isNotEmpty) {
        downloadNotificationIntent.value = DownloadNotificationIntent(
          action: action,
          downloadId: downloadId,
        );
        return;
      }
    }
    _handlePayload(response.payload);
  }

  void _handlePayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final Object? decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final String route = decoded['r']?.toString() ?? '';
      if (route.isEmpty) return;
      notificationIntent.value = NotificationTarget(route);
    } on Object {
      // A malformed payload is ignored.
    }
  }

  /// Downloads the cover once into the cache, for the expanded notification.
  Future<String?> _coverFile(String url) async {
    if (url.isEmpty) return null;
    HttpClient? client;
    try {
      final Directory directory = await getTemporaryDirectory();
      // A stable name per address: the app and the background isolate must
      // find the same cached cover, and String.hashCode differs per isolate.
      var name = 0x811c9dc5;
      for (final int unit in url.codeUnits) {
        name ^= unit;
        name = (name * 0x01000193) & 0xFFFFFFFF;
      }
      final File file = File(
        '${directory.path}/anilord_notify_${name.toRadixString(16)}.img',
      );
      if (await file.exists() && await file.length() > 0) return file.path;

      client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final HttpClientRequest request = await client.getUrl(Uri.parse(url));
      final HttpClientResponse response = await request.close();
      if (response.statusCode != HttpStatus.ok) return null;
      final List<int> bytes = await response.fold<List<int>>(
        <int>[],
        (List<int> previous, List<int> chunk) => previous..addAll(chunk),
      );
      if (bytes.isEmpty) return null;
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } on Object catch (error, stack) {
      DiagnosticsLog.instance.error('notify', error, stack);
      return null;
    } finally {
      client?.close(force: true);
    }
  }
}
