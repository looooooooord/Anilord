import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One file that now lives in the device's shared video library.
@immutable
class LibraryFile {
  const LibraryFile({required this.uri, required this.path});

  /// The `content://` address, which is what other apps open.
  final String uri;

  /// The absolute path the player reads; empty when the platform hides it.
  final String path;
}

/// One downloaded segment, with the key that protects it when the playlist
/// encrypts its media.
@immutable
class HlsSegmentSource {
  const HlsSegmentSource({required this.path, this.keyPath, this.iv});

  final String path;
  final String? keyPath;

  /// The hex initialisation vector published beside the key.
  final String? iv;
}

/// The single bridge to the platform for everything that leaves app storage:
/// publishing a finished episode to the gallery, deleting it again, merging
/// and decrypting HLS segments into one playable file.
class MediaLibrary {
  const MediaLibrary();

  static const MethodChannel _channel = MethodChannel('com.anilord.app/media');

  /// Asks for storage access on Android 7–9. Android 10 and newer never needs
  /// it for the app's own media.
  Future<bool> requestAccess() async {
    try {
      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } on Object {
      return false;
    }
  }

  /// Copies [path] into `Movies/Anilord/<album>/` and returns its address.
  Future<LibraryFile?> publish({
    required String path,
    required String displayName,
    required String title,
    required String mimeType,
    required String album,
  }) async {
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('publish', <String, Object?>{
            'path': path,
            'displayName': displayName,
            'title': title,
            'mimeType': mimeType,
            'album': album,
          });
      if (raw == null) return null;
      final String? uri = raw['uri'] as String?;
      if (uri == null || uri.isEmpty) return null;
      return LibraryFile(uri: uri, path: raw['path'] as String? ?? '');
    } on Object {
      return null;
    }
  }

  /// Publishes a screenshot into `Pictures/Anilord/` through MediaStore; no
  /// broad permission is needed on Android 10 and newer.
  Future<LibraryFile?> publishImage({
    required String path,
    required String displayName,
  }) async {
    try {
      final Map<Object?, Object?>? raw = await _channel.invokeMapMethod<Object?, Object?>(
        'publishImage',
        <String, Object?>{'path': path, 'displayName': displayName},
      );
      if (raw == null) return null;
      final String? uri = raw['uri'] as String?;
      if (uri == null || uri.isEmpty) return null;
      return LibraryFile(uri: uri, path: raw['path'] as String? ?? '');
    } on Object {
      return null;
    }
  }

  /// Removes a published file when the user deletes the download.
  Future<bool> remove(String? uri) async {
    if (uri == null || uri.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('remove', <String, Object?>{
            'uri': uri,
          }) ??
          false;
    } on Object {
      return false;
    }
  }

  /// Decrypts and concatenates the segments of one episode into [outputPath].
  ///
  /// The work runs on a background thread on the platform side, so a long
  /// episode never blocks the interface.
  Future<bool> mergeSegments({
    required String outputPath,
    required List<HlsSegmentSource> segments,
    String? initPath,
  }) async {
    if (segments.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('mergeHls', <String, Object?>{
            'outputPath': outputPath,
            'initPath': initPath,
            'segments': <Map<String, Object?>>[
              for (final HlsSegmentSource segment in segments)
                <String, Object?>{
                  'path': segment.path,
                  'keyPath': segment.keyPath,
                  'iv': segment.iv,
                },
            ],
          }) ??
          false;
    } on Object {
      return false;
    }
  }
}

/// The name an episode takes in the shared library.
///
/// A series episode is `<anime name> <number>`, a movie is
/// `<anime name> 🍿`; characters a file system refuses are replaced safely.
String libraryDisplayName({
  required String title,
  required int episodeNumber,
  required bool isMovie,
  required String extension,
}) {
  final String base = isMovie ? '$title 🍿' : '$title $episodeNumber';
  return '${sanitizeLibraryName(base)}.$extension';
}

/// Strips every character a file name cannot carry and keeps it short.
String sanitizeLibraryName(String value) {
  String clean = value
      .replaceAll(RegExp(r'[/\\:*?"<>|\u0000-\u001f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  clean = clean.replaceAll(RegExp(r'[.\s]+$'), '');
  if (clean.length > 110) clean = clean.substring(0, 110).trim();
  if (clean.isEmpty) clean = 'Anilord';
  return clean;
}
