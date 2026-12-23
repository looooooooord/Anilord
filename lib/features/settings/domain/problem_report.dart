import 'package:flutter/foundation.dart';

/// Stable machine values stored in Firestore. They are never translated and
/// never carry a source name or a URL.
enum ProblemReportType {
  playback('playback'),
  badQuality('bad_quality'),
  wrongSubtitles('wrong_subtitles'),
  audioSync('audio_sync'),
  wrongInfo('wrong_info'),
  other('other');

  const ProblemReportType(this.wireValue);

  final String wireValue;

  static ProblemReportType? fromWire(String? value) {
    for (final ProblemReportType type in values) {
      if (type.wireValue == value) return type;
    }
    return null;
  }
}

/// The one report schema shared by the app and firestore.rules.
abstract final class ProblemReportSchema {
  static const String collection = 'reports';

  static const List<String> requiredKeys = <String>[
    'type',
    'uid',
    'createdAt',
  ];

  static const List<String> optionalKeys = <String>[
    'note',
    'animeTitle',
    'episodeNumber',
    'sourceIndex',
    'serverIndex',
    'appVersion',
    'deviceModel',
    'osVersion',
  ];

  static const List<String> allowedKeys = <String>[
    ...requiredKeys,
    ...optionalKeys,
  ];

  static const int maxNoteLength = 500;
  static const int maxTitleLength = 200;
  static const int maxAppVersionLength = 32;
  static const int maxDeviceLength = 64;
  static const int maxSourceIndex = 3;
  static const int maxServerIndex = 50;
  static const int maxEpisodeNumber = 100000;

  /// Maps an internal source id to a neutral 1-based index. The stored report
  /// never names a source.
  static int opaqueSourceIndex(String? sourceId) {
    switch (sourceId) {
      case 'catalogue':
        return 1;
      case 'cartoon-sp':
        return 2;
      case 'cartoon-tg':
        return 3;
      default:
        return 1;
    }
  }
}

/// One validated report before the server timestamp is added.
@immutable
class ProblemReportDraft {
  const ProblemReportDraft({
    required this.type,
    required this.uid,
    this.note = '',
    this.animeTitle,
    this.episodeNumber,
    this.sourceIndex,
    this.serverIndex,
    this.appVersion,
    this.deviceModel,
    this.osVersion,
  });

  final ProblemReportType type;
  final String uid;
  final String note;
  final String? animeTitle;
  final int? episodeNumber;
  final int? sourceIndex;
  final int? serverIndex;
  final String? appVersion;
  final String? deviceModel;
  final String? osVersion;

  String _clip(String value, int max) =>
      value.length > max ? value.substring(0, max) : value;

  /// The exact document fields, without `createdAt` (the caller adds the
  /// server timestamp). Absent optional values are omitted, never null.
  Map<String, Object?> toFields() {
    final String trimmedNote = note.trim();
    final String? title = animeTitle?.trim();
    final String? version = appVersion?.trim();
    final String? device = deviceModel?.trim();
    final String? os = osVersion?.trim();
    final int? episode = episodeNumber;
    return <String, Object?>{
      'type': type.wireValue,
      'uid': uid,
      if (trimmedNote.isNotEmpty)
        'note': _clip(trimmedNote, ProblemReportSchema.maxNoteLength),
      if (title != null && title.isNotEmpty)
        'animeTitle': _clip(title, ProblemReportSchema.maxTitleLength),
      if (episode != null && episode >= 1 && episode <= ProblemReportSchema.maxEpisodeNumber)
        'episodeNumber': episode,
      if (sourceIndex != null &&
          sourceIndex! >= 1 &&
          sourceIndex! <= ProblemReportSchema.maxSourceIndex)
        'sourceIndex': sourceIndex,
      if (serverIndex != null &&
          serverIndex! >= 0 &&
          serverIndex! <= ProblemReportSchema.maxServerIndex)
        'serverIndex': serverIndex,
      if (version != null && version.isNotEmpty)
        'appVersion': _clip(version, ProblemReportSchema.maxAppVersionLength),
      if (device != null && device.isNotEmpty)
        'deviceModel': _clip(device, ProblemReportSchema.maxDeviceLength),
      if (os != null && os.isNotEmpty)
        'osVersion': _clip(os, ProblemReportSchema.maxDeviceLength),
    };
  }
}
