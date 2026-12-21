import 'dart:io';

import 'package:anilord/features/downloads/data/media_library.dart';
import 'package:path_provider/path_provider.dart';

/// Saves a captured frame into the device gallery, in its own «Anilord»
/// album. The file leaves the private app folder after it is published.
class ScreenshotService {
  const ScreenshotService();

  /// Publishes [bytes] as a JPEG in `Pictures/Anilord/` through MediaStore.
  /// Returns the saved file path, or `null` when saving failed.
  Future<String?> saveToGallery(
    List<int> bytes, {
    required String fileName,
  }) async {
    final Directory temp = await getTemporaryDirectory();
    final Directory folder = Directory('${temp.path}/screenshots');
    try {
      if (!folder.existsSync()) folder.createSync(recursive: true);
      final File file = File('${folder.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      final LibraryFile? published = await const MediaLibrary()
          .publishImage(path: file.path, displayName: fileName);
      if (published != null && published.path.isNotEmpty) {
        return published.path;
      }
      if (published != null && published.uri.isNotEmpty) {
        return published.path.isNotEmpty ? published.path : file.path;
      }
      return null;
    } on Object {
      return null;
    }
  }
}
