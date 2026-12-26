import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The decoded brand mark for the entry stage. Decoded before the first frame
/// (bounded) so the Flutter frame shows the same mark as the native splash.
final entryLogoImageProvider = Provider<ui.Image?>((Ref ref) => null);

const String entryLogoAsset = 'assets/branding/logo_mark.png';

/// Decodes the transparent mark once at high resolution. Returns null when the
/// asset or decoder fails or the timeout passes; startup never hangs for it.
Future<ui.Image?> loadEntryLogo({
  Duration timeout = const Duration(milliseconds: 650),
  int targetSize = 512,
}) {
  // One deadline for the whole load (asset, codec and frame), so the first
  // frame can never wait longer than [timeout] for the mark.
  return _decodeEntryLogo(targetSize).timeout(timeout, onTimeout: () => null);
}

Future<ui.Image?> _decodeEntryLogo(int targetSize) async {
  try {
    final ByteData data = await rootBundle.load(entryLogoAsset);
    final ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: targetSize,
      targetHeight: targetSize,
    );
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  } on Object {
    return null;
  }
}
