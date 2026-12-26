import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/features/downloads/data/download_notifications.dart';
import 'package:anilord/features/notifications/domain/notification_report.dart';
import 'package:anilord/features/notifications/domain/notification_target.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared-preferences key that carries a notification action handled in the
/// background isolate until the app is awake to apply it.
const String pendingDownloadActionKey = 'downloads.pending_action.v1';

/// Reads a download action id (`pause:<id>`, `resume:<id>`, `retry:<id>`,
/// `cancel:<id>`). Returns null for every other notification action/tap.
DownloadNotificationIntent? parseDownloadAction(String? actionId) {
  if (actionId == null || !actionId.contains(':')) return null;
  final int split = actionId.indexOf(':');
  final String verb = actionId.substring(0, split);
  final String downloadId = actionId.substring(split + 1);
  if (downloadId.isEmpty) return null;
  final DownloadNotificationAction? action = switch (verb) {
    'pause' => DownloadNotificationAction.pause,
    'resume' => DownloadNotificationAction.resume,
    'retry' => DownloadNotificationAction.retry,
    'cancel' => DownloadNotificationAction.cancel,
    _ => null,
  };
  if (action == null) return null;
  return DownloadNotificationIntent(action: action, downloadId: downloadId);
}

/// Entry point invoked by flutter_local_notifications in the background
/// isolate when a notification action is pressed while the app process is
/// dead. It records the intent so the next launch applies it to the right
/// download task, even before the first frame is built.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  final DownloadNotificationIntent? intent = parseDownloadAction(
    response.actionId,
  );
  if (intent == null) return;
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      pendingDownloadActionKey,
      jsonEncode(<String, String>{
        'action': intent.action.name,
        'id': intent.downloadId,
      }),
    );
  } on Object {
    // The launch-details action id is still handled when the app opens.
  }
}

/// Applies and clears an action left by the background isolate.
Future<DownloadNotificationIntent?> consumePendingDownloadAction() async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(pendingDownloadActionKey);
    if (raw == null || raw.isEmpty) return null;
    await prefs.remove(pendingDownloadActionKey);
    final Object? decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final String actionName = decoded['action']?.toString() ?? '';
    final String id = decoded['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    for (final DownloadNotificationAction action
        in DownloadNotificationAction.values) {
      if (action.name == actionName) {
        return DownloadNotificationIntent(action: action, downloadId: id);
      }
    }
  } on Object {
    // Malformed pending action is ignored.
  }
  return null;
}

/// Replaces the platform plugin in tests; matches `plugin.show` parameters.
typedef NotificationShowOverride =
    Future<void> Function({
      required int id,
      String? title,
      String? body,
      String? payload,
      required NotificationDetails notificationDetails,
    });

/// Shows the two kinds of episode notification and turns a tap into a route.
///
/// The channel names are passed in at start-up so they follow the app language.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// The monochrome silhouette generated from the logo.
  static const String smallIcon = 'ic_stat_anilord';
  static const String episodesChannelId = 'new_episodes';
  static const String libraryChannelId = 'library_updates';
  static const String downloadsChannelId = 'downloads';
  static const String updatesChannelId = 'app_updates';

  /// The id of the single update card, so a newer version replaces the older.
  static const int updateNotificationId = 9002;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  String _episodesChannelName = '';
  String _libraryChannelName = '';
  String _downloadsChannelName = '';
  String _updatesChannelName = '';
  bool _ready = false;
  Future<bool>? _permission;
  NotificationShowOverride? _showOverride;
  Future<String?> Function(String url)? _coverOverride;
  bool? _enabledOverride;
  Future<NotificationAppLaunchDetails?> Function()? _launchOverride;

  bool get isReady => _ready;

  /// Test seam: replaces the platform plugin, the permission and the cover
  /// downloader. Calling it without arguments clears every override.
  void debugConfigure({
    bool? ready,
    bool? enabled,
    Future<String?> Function(String url)? cover,
    NotificationShowOverride? show,
    Future<NotificationAppLaunchDetails?> Function()? launch,
  }) {
    if (ready != null) _ready = ready;
    _enabledOverride = enabled;
    _coverOverride = cover;
    _showOverride = show;
    _launchOverride = launch;
  }

  Future<void> initialize({
    required String episodesChannelName,
    required String libraryChannelName,
    String downloadsChannelName = '',
    String updatesChannelName = '',
  }) async {
    _episodesChannelName = episodesChannelName;
    _libraryChannelName = libraryChannelName;
    _downloadsChannelName = downloadsChannelName;
    _updatesChannelName = updatesChannelName.isEmpty
        ? episodesChannelName
        : updatesChannelName;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(smallIcon),
      ),
      onDidReceiveNotificationResponse: _handleResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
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
        importance: Importance.high,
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
        _updatesChannelName,
        importance: Importance.defaultImportance,
      ),
    );
    _ready = true;
    DiagnosticsLog.instance.event('notify', 'service ready');
  }

  /// One card that tells the user a newer build is published.
  Future<void> showAppUpdate({
    required String title,
    required String body,
    String route = '',
  }) async {
    if (!await _ensureReady()) return;
    try {
      await _plugin.show(
        id: updateNotificationId,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            updatesChannelId,
            _updatesChannelName,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            autoCancel: true,
            color: const Color(0xFFF50417),
          ),
        ),
      );
    } on Object {
      // The update sheet still tells the user.
    }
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
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            downloadsChannelId,
            _downloadsChannelName,
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            ongoing: !paused,
            autoCancel: paused,
            showProgress: !paused,
            indeterminate: paused,
            maxProgress: 100,
            progress: progress.clamp(0, 100),
            subText: paused ? null : '${progress.clamp(0, 100)}%',
            category: AndroidNotificationCategory.progress,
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
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            downloadsChannelId,
            _downloadsChannelName,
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
            largeIcon: cover == null ? null : FilePathAndroidBitmap(cover),
            downloadsChannelId,
            _downloadsChannelName,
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
    final bool? override = _enabledOverride;
    if (override != null) return override;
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

  /// The channels the system knows right now, with their importance and
  /// whether the user turned them off. Missing channels are reported later by
  /// the diagnostics page.
  Future<List<NotificationChannelStatus>> channelStatuses() async {
    final List<NotificationChannelStatus> result =
        <NotificationChannelStatus>[];
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final List<AndroidNotificationChannel> channels =
          await android?.getNotificationChannels() ??
          const <AndroidNotificationChannel>[];
      for (final AndroidNotificationChannel channel in channels) {
        if (!_knownChannels.contains(channel.id)) continue;
        result.add(
          NotificationChannelStatus(
            id: channel.id,
            name: channel.name,
            importance: channel.importance.name,
            blocked: channel.importance == Importance.none,
            exists: true,
          ),
        );
      }
    } on Object catch (error) {
      DiagnosticsLog.instance.error('notify', error);
    }
    return result;
  }

  static const Set<String> _knownChannels = <String>{
    episodesChannelId,
    libraryChannelId,
    downloadsChannelId,
    updatesChannelId,
  };

  /// A notification is dropped only when the system itself refuses it.
  ///
  /// The permission is re-read instead of being remembered: a user who turns
  /// it on in the system settings gets the very next card, without a restart.
  /// Android silently refuses a second runtime request, so asking again never
  /// opens a dialog the user has already answered.
  Future<bool> _ensureReady() async {
    if (!_ready) return false;
    return areEnabled();
  }

  Future<void> _show({
    required int id,
    String? title,
    String? body,
    String? payload,
    required NotificationDetails notificationDetails,
  }) async {
    final NotificationShowOverride? override = _showOverride;
    if (override != null) {
      await override(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: notificationDetails,
      );
      return;
    }
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: notificationDetails,
    );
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
      return granted;
    } on Object {
      // Fall back to what the system currently allows.
      return areEnabled();
    }
  }

  /// Reads the notification that launched the app, if any.
  Future<void> consumeLaunch() async {
    try {
      final Future<NotificationAppLaunchDetails?> Function()? override =
          _launchOverride;
      final NotificationAppLaunchDetails? details = override != null
          ? await override()
          : await _plugin.getNotificationAppLaunchDetails();
      if (details != null && details.didNotificationLaunchApp) {
        final NotificationResponse? response = details.notificationResponse;
        if (response != null) {
          final DownloadNotificationIntent? action = parseDownloadAction(
            response.actionId,
          );
          if (action != null) {
            downloadNotificationIntent.value = action;
          } else {
            _handlePayload(response.payload);
          }
        }
      }
    } on Object {
      // A missing launch detail simply means the app was opened by the user.
    }
    final DownloadNotificationIntent? pending =
        await consumePendingDownloadAction();
    if (pending != null) downloadNotificationIntent.value = pending;
  }

  /// One episode card. A library title gets the louder channel, the big cover
  /// and the «شاهد الآن» action; the others get the regular episode channel.
  /// Returns true only when the system accepted the card.
  Future<bool> showLibraryEpisode({
    required int id,
    required String title,
    required String body,
    required String coverUrl,
    required String route,
    bool highPriority = true,
    String watchLabel = '',
  }) async {
    if (!await _ensureReady()) {
      DiagnosticsLog.instance.event('notify', 'episode dropped: not allowed');
      return false;
    }
    final String? cover = await _coverFile(coverUrl);
    final AndroidBitmap<Object>? bitmap = cover == null
        ? null
        : FilePathAndroidBitmap(cover);
    try {
      await _show(
        id: id,
        title: title,
        body: body,
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            highPriority ? libraryChannelId : episodesChannelId,
            highPriority ? _libraryChannelName : _episodesChannelName,
            importance: highPriority
                ? Importance.high
                : Importance.defaultImportance,
            priority: highPriority ? Priority.high : Priority.defaultPriority,
            groupKey: highPriority ? libraryChannelId : episodesChannelId,
            styleInformation: bitmap == null
                ? null
                : BigPictureStyleInformation(
                    bitmap,
                    contentTitle: title,
                    summaryText: body,
                    showBigPictureWhenCollapsed: true,
                  ),
            largeIcon: bitmap,
            actions: highPriority && watchLabel.isNotEmpty
                ? <AndroidNotificationAction>[
                    AndroidNotificationAction(
                      'watch',
                      watchLabel,
                      showsUserInterface: true,
                      cancelNotification: true,
                    ),
                  ]
                : null,
            color: const Color(0xFFF50417),
          ),
        ),
      );
      return true;
    } on Object catch (error) {
      DiagnosticsLog.instance.error('notify', error);
      return false;
    }
  }

  /// The grouped summary of everything beyond the per-check cap.
  Future<bool> showDigest({
    required String title,
    required List<String> lines,
    required String route,
  }) async {
    if (!await _ensureReady()) return false;
    try {
      await _show(
        id: 9001,
        title: title,
        body: lines.isEmpty ? null : lines.join(' • '),
        payload: jsonEncode(<String, String>{'r': route}),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            episodesChannelId,
            _episodesChannelName,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            groupKey: episodesChannelId,
            styleInformation: InboxStyleInformation(lines, contentTitle: title),
            color: const Color(0xFFF50417),
          ),
        ),
      );
      return true;
    } on Object catch (error) {
      DiagnosticsLog.instance.error('notify', error);
      return false;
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
    final DownloadNotificationIntent? intent = parseDownloadAction(
      response.actionId,
    );
    if (intent != null) {
      downloadNotificationIntent.value = intent;
      return;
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
  /// A slow or broken image gives up quickly and never blocks the card.
  Future<String?> _coverFile(String url) async {
    if (url.isEmpty) return null;
    final Future<String?> Function(String url)? override = _coverOverride;
    if (override != null) {
      try {
        return await override(url);
      } on Object {
        return null;
      }
    }
    try {
      return await _downloadCover(url).timeout(
        const Duration(seconds: 8),
        onTimeout: () => null,
      );
    } on Object {
      return null;
    }
  }

  Future<String?> _downloadCover(String url) async {
    final Directory directory = await getTemporaryDirectory();
    final File file = File(
      '${directory.path}/anilord_notify_${url.hashCode}.img',
    );
    if (await file.exists() && await file.length() > 0) return file.path;

    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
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
    } finally {
      client.close(force: true);
    }
  }
}
