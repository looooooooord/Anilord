import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/theme/app_typography.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/app_toast.dart';

/// Whether a card is being drawn and shared right now, so the button that
/// started it can show a small spinner instead of a second tap.
final NotifierProvider<ShareBusy, bool> shareBusyProvider =
    NotifierProvider<ShareBusy, bool>(ShareBusy.new);

class ShareBusy extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// Shares one ready-to-post card. There is no choice and no sheet: one tap
/// draws the card and opens the share sheet of the system.
Future<void> showShareSheet(
  BuildContext context, {
  required AnimeSummary summary,
  AnimeDetails? details,
}) async {
  final ProviderContainer container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  if (container.read(shareBusyProvider)) return;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  container.read(shareBusyProvider.notifier).set(true);
  File? file;
  try {
    // The cover is read from the cache before the card is drawn, so the PNG
    // carries the real picture and not an empty frame.
    final String url = summary.coverUrl;
    if (url.isNotEmpty) {
      try {
        await precacheImage(
          ResizeImage(
            CachedNetworkImageProvider(url),
            width: ShareCard.coverHeight.round(),
          ),
          context,
        );
      } catch (_) {
        // A missing cover leaves the neutral frame; the card still exports.
      }
    }
    if (context.mounted) {
      try {
        await precacheImage(
          const AssetImage('assets/branding/logo_mark.png'),
          context,
        );
      } catch (_) {}
    }
    final Uint8List bytes = await _renderCard(overlay, summary, details);
    final Directory dir = await getTemporaryDirectory();
    file = File('${dir.path}/anilord-share-${summary.ref.key.hashCode}.png');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(file.path, mimeType: 'image/png')]),
    );
  } catch (_) {
    if (context.mounted) AppToast.error(context, l10n.shareFailed);
  } finally {
    container.read(shareBusyProvider.notifier).set(false);
    try {
      await file?.delete();
    } catch (_) {}
  }
}

/// Draws [ShareCard] off screen, waits one frame for its cover, and returns the
/// PNG at three times the logical size.
Future<Uint8List> _renderCard(
  OverlayState overlay,
  AnimeSummary summary,
  AnimeDetails? details,
) async {
  final GlobalKey key = GlobalKey();
  final OverlayEntry entry = OverlayEntry(
    builder: (BuildContext context) => Positioned(
      left: -ShareCard.width * 4,
      top: 0,
      width: ShareCard.width,
      child: RepaintBoundary(
        key: key,
        child: ShareCard(summary: summary, details: details),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    await WidgetsBinding.instance.endOfFrame;
    final RenderRepaintBoundary? boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('no boundary');
    final ui.Image image = await boundary.toImage(pixelRatio: 3);
    final ByteData? data = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    image.dispose();
    if (data == null) throw StateError('no bytes');
    return data.buffer.asUint8List();
  } finally {
    entry.remove();
  }
}

/// The exported card: 1080 wide, as tall as its content, dark with brand red as
/// the only accent. Its direction follows the app language.
class ShareCard extends StatelessWidget {
  const ShareCard({required this.summary, this.details, super.key});

  static const double width = 1080;
  static const double coverHeight = 1080;
  static const double _pad = 56;
  static const Color _accent = Color(0xFFFF6B73);

  final AnimeSummary summary;
  final AnimeDetails? details;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final bool isMovie = summary.type == AnimeType.movie;
    final int? episodes = details?.totalEpisodes;
    final String? story = details?.synopsis?.trim();
    final List<String> genres = <String>[
      for (final String genre in summary.genres)
        if (genre.trim().isNotEmpty) genre.trim(),
    ].take(4).toList(growable: false);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1)),
      child: Directionality(
        textDirection: Directionality.of(context),
        child: Container(
          width: width,
          decoration: BoxDecoration(color: AppPalette.dark.surface),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // The cover keeps its own shape and is cropped, never stretched.
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(40),
                ),
                child: SizedBox(
                  height: coverHeight,
                  child: AppNetworkImage(
                    url: summary.coverUrl,
                    width: width,
                    height: coverHeight,
                    cacheWidth: width.round(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  _pad,
                  44,
                  _pad,
                  40,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BalancedText(
                      AppTitleText.isolate(summary.title),
                      maxLines: 3,
                      textAlign: TextAlign.start,
                      textDirection: AppTitleText.directionOf(summary.title),
                      semanticsLabel: summary.title,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        color: Colors.white,
                        fontSize: 76,
                        fontWeight: FontWeight.w700,
                        height: 1.22,
                      ),
                    ),
                    if (story != null && story.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 28),
                      Text(
                        story,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          color: Colors.white.withValues(alpha: 0.66),
                          fontSize: 33,
                          height: 1.6,
                        ),
                      ),
                    ],
                    if (genres.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 30),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: <Widget>[
                          for (final String genre in genres)
                            Container(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 20,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Text(
                                genre,
                                style: const TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  color: Colors.white,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: <Widget>[
                        if (isMovie || (episodes ?? 0) > 0) ...<Widget>[
                          Icon(
                            isMovie
                                ? PhosphorIconsRegular.filmStrip
                                : PhosphorIconsRegular.listNumbers,
                            size: 30,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isMovie
                                ? l10n.typeMovie
                                : numbers.text(
                                    l10n.episodeCountLabel(episodes ?? 0),
                                  ),
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 29,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (summary.rating != null) ...<Widget>[
                          const Spacer(),
                          Icon(
                            PhosphorIconsFill.star,
                            size: 30,
                            color: _accent,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            numbers.decimal(summary.rating!),
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              color: _accent,
                              fontSize: 31,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              // The closing bar: the accent, the logo and where to watch.
              Container(
                margin: const EdgeInsetsDirectional.fromSTEB(_pad, 0, _pad, 40),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 30,
                  vertical: 22,
                ),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: _accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Image.asset(
                      'assets/branding/logo_mark.png',
                      height: 54,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Text(
                        l10n.shareCardCta,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      PhosphorIconsRegular.arrowSquareOut,
                      size: 34,
                      color: _accent,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
