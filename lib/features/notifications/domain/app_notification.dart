import 'package:flutter/foundation.dart';

/// What an entry in the notifications centre is about.
enum AppNotificationKind { episode, appUpdate, downloadDone, downloadFailed }

/// One row of the in-app notifications centre.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
    this.coverUrl = '',
    this.route = '',
    this.read = false,
  });

  final String id;
  final AppNotificationKind kind;

  /// The title name; the download line uses the same field.
  final String title;
  final String body;
  final String coverUrl;

  /// Where a tap leads, already resolved by the producer.
  final String route;
  final DateTime createdAt;
  final bool read;

  bool get isDownload =>
      kind == AppNotificationKind.downloadDone ||
      kind == AppNotificationKind.downloadFailed;

  AppNotification copyWith({bool? read}) => AppNotification(
    id: id,
    kind: kind,
    title: title,
    body: body,
    coverUrl: coverUrl,
    route: route,
    createdAt: createdAt,
    read: read ?? this.read,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    'title': title,
    'body': body,
    'coverUrl': coverUrl,
    'route': route,
    'createdAt': createdAt.toIso8601String(),
    'read': read,
  };

  static AppNotification fromJson(Map<String, Object?> json) {
    return AppNotification(
      id: json['id']?.toString() ?? '',
      kind: AppNotificationKind.values.firstWhere(
        (AppNotificationKind value) => value.name == json['kind'],
        orElse: () => AppNotificationKind.episode,
      ),
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      coverUrl: json['coverUrl']?.toString() ?? '',
      route: json['route']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      read: json['read'] == true,
    );
  }
}
