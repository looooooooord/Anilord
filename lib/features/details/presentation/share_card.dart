import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// The pixels of one shared title card: a portrait cover on top, and the
/// text block underneath it, on the canvas, never over the cover.
class ShareCardSpec {
  const ShareCardSpec({
    required this.title,
    required this.coverUrl,
    required this.infoLine,
    required this.callToAction,
    required this.rtl,
    this.synopsis,
    this.link,
  });

  final String title;
  final String coverUrl;

  /// The episode count (or «فيلم») and the rating, joined with a dot.
  final String infoLine;
  final String callToAction;
  final bool rtl;
  final String? synopsis;

  /// The title page address. Empty today, so no line is drawn.
  final String? link;
}

const double _width = 720;
const double _coverHeight = 1080;
const double _side = 48;

/// Draws the card and writes it to a temporary PNG. Returns null when the
/// device cannot produce one; the caller then shares text only.
Future<File?> buildShareCard(ShareCardSpec spec) async {
  try {
    final ui.Image? cover = await _loadCover(spec.coverUrl);
    final ui.TextDirection direction = spec.rtl
        ? ui.TextDirection.rtl
        : ui.TextDirection.ltr;

    TextPainter text(
      String value,
      TextStyle style, {
      int maxLines = 1,
    }) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textAlign: TextAlign.center,
        textDirection: direction,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: _width - _side * 2);
      return painter;
    }

    final TextPainter title = text(
      spec.title,
      AppTextStyles.shareCardTitle,
      maxLines: 2,
    );
    final String synopsis = (spec.synopsis ?? '').trim();
    final TextPainter? story = synopsis.isEmpty
        ? null
        : text(synopsis, AppTextStyles.shareCardStory, maxLines: 4);
    final TextPainter? info = spec.infoLine.trim().isEmpty
        ? null
        : text(spec.infoLine, AppTextStyles.shareCardInfo);
    final TextPainter callToAction = text(
      spec.callToAction,
      AppTextStyles.shareCardAction,
    );
    final String link = (spec.link ?? '').trim();
    final TextPainter? linkPainter = link.isEmpty
        ? null
        : text(link, AppTextStyles.shareCardLink);

    double footer = 56 + title.height;
    if (story != null) footer += 22 + story.height;
    if (info != null) footer += 30 + 1 + 26 + info.height;
    footer += 34 + callToAction.height;
    if (linkPainter != null) footer += 14 + linkPainter.height;
    footer += 64;

    final int totalHeight = (_coverHeight + footer).ceil();

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, _width, totalHeight.toDouble()),
      ui.Paint()..color = AppColors.charcoalScaffold,
    );

    // The cover keeps its portrait frame; the artwork is cropped to fill it.
    canvas.save();
    canvas.clipRect(const ui.Rect.fromLTWH(0, 0, _width, _coverHeight));
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, _width, _coverHeight),
      ui.Paint()..color = AppColors.previewTop,
    );
    if (cover != null) {
      final double scale = math.max(
        _width / cover.width,
        _coverHeight / cover.height,
      );
      final double drawWidth = cover.width * scale;
      final double drawHeight = cover.height * scale;
      canvas.drawImageRect(
        cover,
        ui.Rect.fromLTWH(0, 0, cover.width.toDouble(), cover.height.toDouble()),
        ui.Rect.fromLTWH(
          (_width - drawWidth) / 2,
          (_coverHeight - drawHeight) / 2,
          drawWidth,
          drawHeight,
        ),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
    }
    canvas.restore();

    double y = _coverHeight + 56;
    title.paint(canvas, ui.Offset(_side, y));
    y += title.height;
    if (story != null) {
      y += 22;
      story.paint(canvas, ui.Offset(_side, y));
      y += story.height;
    }
    if (info != null) {
      y += 30;
      canvas.drawRect(
        ui.Rect.fromLTWH(_side, y, _width - _side * 2, 1),
        ui.Paint()..color = AppColors.surfaceOnLight.withValues(alpha: 0.14),
      );
      y += 1 + 26;
      info.paint(canvas, ui.Offset(_side, y));
      y += info.height;
    }
    y += 34;
    callToAction.paint(canvas, ui.Offset(_side, y));
    y += callToAction.height;
    if (linkPainter != null) {
      y += 14;
      linkPainter.paint(canvas, ui.Offset(_side, y));
    }

    final ui.Picture picture = recorder.endRecording();
    final ui.Image card = await picture.toImage(
      _width.toInt(),
      totalHeight,
    );
    final ByteData? bytes = await card.toByteData(
      format: ui.ImageByteFormat.png,
    );
    cover?.dispose();
    card.dispose();
    picture.dispose();
    if (bytes == null) return null;

    final Directory directory = await getTemporaryDirectory();
    final File file = File(
      '${directory.path}/share-${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    return file;
  } catch (_) {
    return null;
  }
}

Future<ui.Image?> _loadCover(String url) async {
  if (url.trim().isEmpty) return null;
  try {
    final Response<List<int>> response = await Dio().get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: true,
        receiveTimeout: const Duration(seconds: 12),
        headers: <String, String>{'User-Agent': 'Mozilla/5.0'},
      ),
    );
    final List<int>? data = response.data;
    if (data == null || data.isEmpty) return null;
    final ui.Codec codec = await ui.instantiateImageCodec(
      Uint8List.fromList(data),
    );
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  }
}
