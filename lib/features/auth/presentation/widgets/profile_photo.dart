import 'dart:convert';
import 'dart:io';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// The largest photo kept in the avatar document, in bytes. Base64 adds a
/// third, so this stays below the 55 000 characters the rules allow.
const int kAvatarMaxBytes = 38000;

/// The qualities tried in order until the photo fits [kAvatarMaxBytes].
const List<int> _kQualities = <int>[82, 70, 58, 46, 36, 28, 20];

/// Picks a photo from the gallery, crops it in a circle and compresses it
/// to 256×256 JPEG under [kAvatarMaxBytes], returned as a data URL.
///
/// The picker uses the Android photo picker (no storage permission), the crop
/// runs in the crop UI and the compression is done natively off the UI thread
/// (EXIF orientation corrected), so the page never blocks on a large image.
/// Returns null when nothing was picked, and throws [PhotoTooLargeException]
/// when even the lowest quality does not fit.
Future<String?> pickProfilePhoto(
  BuildContext context, {
  required AppLocalizations l10n,
}) async {
  final ThemeData theme = Theme.of(context);
  final XFile? picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1280,
    maxHeight: 1280,
    imageQuality: 92,
  );
  if (picked == null) return null;

  final CroppedFile? cropped = await ImageCropper().cropImage(
    sourcePath: picked.path,
    aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
    compressFormat: ImageCompressFormat.jpg,
    compressQuality: 92,
    uiSettings: <PlatformUiSettings>[
      AndroidUiSettings(
        toolbarTitle: l10n.cropImageTitle,
        toolbarColor: theme.colorScheme.surface,
        toolbarWidgetColor: theme.colorScheme.onSurface,
        initAspectRatio: CropAspectRatioPreset.square,
        lockAspectRatio: true,
        cropStyle: CropStyle.circle,
        aspectRatioPresets: const <CropAspectRatioPreset>[
          CropAspectRatioPreset.square,
        ],
      ),
      IOSUiSettings(
        title: l10n.cropImageTitle,
        aspectRatioLockEnabled: true,
        aspectRatioPresets: const <CropAspectRatioPreset>[
          CropAspectRatioPreset.square,
        ],
      ),
    ],
  );
  if (cropped == null) return null;

  List<int>? compressed;
  for (final int quality in _kQualities) {
    final List<int>? attempt = await FlutterImageCompress.compressWithFile(
      cropped.path,
      minWidth: 256,
      minHeight: 256,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    if (attempt != null && attempt.isNotEmpty) {
      compressed = attempt;
      if (attempt.length <= kAvatarMaxBytes) break;
    }
  }
  compressed ??= await File(cropped.path).readAsBytes();
  if (compressed.length > kAvatarMaxBytes) {
    throw const PhotoTooLargeException();
  }
  return 'data:image/jpeg;base64,${base64Encode(compressed)}';
}

/// The photo stays too large even at the lowest quality.
class PhotoTooLargeException implements Exception {
  const PhotoTooLargeException();
}
