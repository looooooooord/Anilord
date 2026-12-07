import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';

/// What a notification button asks the downloader to do.
enum DownloadNotificationAction { pause, resume, cancel }

/// One button press, carried from the notification to the running service.
@immutable
class DownloadNotificationIntent {
  const DownloadNotificationIntent({
    required this.action,
    required this.downloadId,
  });

  final DownloadNotificationAction action;
  final String downloadId;
}

/// The last button pressed. The app listens and applies it at once, so the
/// action lands on the same task the interface shows.
final ValueNotifier<DownloadNotificationIntent?> downloadNotificationIntent =
    ValueNotifier<DownloadNotificationIntent?>(null);

/// A thin bridge between the downloader and the notifications plugin, so the
/// engine never touches the Android channel ids or payload format directly.
class DownloadNotifications {
  const DownloadNotifications();

  int _idOf(String downloadId) =>
      AppNotificationTokens.progressIdBase + (downloadId.hashCode & 0x7F);

  Future<void> progress({
    required String downloadId,
    required String title,
    required String body,
    required int percent,
    String coverUrl = '',
    String pauseLabel = '',
    String cancelLabel = '',
  }) {
    return NotificationService.instance.showDownloadProgress(
      id: _idOf(downloadId),
      downloadId: downloadId,
      title: title,
      body: body,
      progress: percent,
      coverUrl: coverUrl,
      pauseLabel: pauseLabel,
      cancelLabel: cancelLabel,
    );
  }

  Future<void> paused({
    required String downloadId,
    required String title,
    required String body,
    required int percent,
    String coverUrl = '',
    String resumeLabel = '',
    String cancelLabel = '',
  }) {
    return NotificationService.instance.showDownloadProgress(
      id: _idOf(downloadId),
      downloadId: downloadId,
      title: title,
      body: body,
      progress: percent,
      coverUrl: coverUrl,
      paused: true,
      resumeLabel: resumeLabel,
      cancelLabel: cancelLabel,
    );
  }

  /// A transfer that waits for a condition to lift. It looks like a paused
  /// task, because both continue from the same place.
  Future<void> waiting({
    required String downloadId,
    required String title,
    required String body,
    required int percent,
    String coverUrl = '',
    String resumeLabel = '',
    String cancelLabel = '',
  }) {
    return NotificationService.instance.showDownloadProgress(
      id: _idOf(downloadId),
      downloadId: downloadId,
      title: title,
      body: body,
      progress: percent,
      coverUrl: coverUrl,
      paused: true,
      resumeLabel: resumeLabel,
      cancelLabel: cancelLabel,
    );
  }

  Future<void> failed({
    required String downloadId,
    required String title,
    required String body,
    String coverUrl = '',
    String retryLabel = '',
    String cancelLabel = '',
  }) {
    return NotificationService.instance.showDownloadFailed(
      id: _idOf(downloadId),
      downloadId: downloadId,
      title: title,
      body: body,
      coverUrl: coverUrl,
      retryLabel: retryLabel,
      cancelLabel: cancelLabel,
    );
  }

  Future<void> summary({
    required String title,
    required List<String> lines,
    required int percent,
  }) {
    return NotificationService.instance.showDownloadSummary(
      id: AppNotificationTokens.summaryId,
      title: title,
      lines: lines,
      progress: percent,
    );
  }

  Future<void> completed({
    required String title,
    required String body,
    String coverUrl = '',
    String route = '/downloads',
  }) {
    return NotificationService.instance.showDownloadComplete(
      id: AppNotificationTokens.summaryId,
      title: title,
      body: body,
      coverUrl: coverUrl,
      route: route,
    );
  }

  Future<void> clear(String downloadId) {
    return NotificationService.instance.cancelDownload(_idOf(downloadId));
  }
}
