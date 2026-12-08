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
import 'package:anilord/core/images/cover_palette.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_details.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/sources/models/enums.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/app_palette.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_title_text.dart';
import 'package:anilord/core/widgets/balanced_text.dart';
import 'package:anilord/core/widgets/rating_star.dart';
import 'package:anilord/core/widgets/app_toast.dart';

/// Share as text, or as a ready-to-post card.
Future<void> showShareSheet(
  BuildContext context, {
  required AnimeSummary summary,
  AnimeDetails? details,
}) async {
  await AppSheets.raw<void>(
    context,
    builder: (BuildContext sheetContext) =>
        _ShareSheet(summary: summary, details: details),
  );
}

class _ShareSheet extends ConsumerStatefulWidget {
  const _ShareSheet({required this.summary, this.details});

  final AnimeSummary summary;
  final AnimeDetails? details;

  @override
  ConsumerState<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends ConsumerState<_ShareSheet> {
  bool _busy = false;

  Future<void> _shareText() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String caption = appNumbersOf(
      context,
    ).text(l10n.shareText(isolatedTitle(widget.summary.title)));
    Navigator.of(context).pop();
    await SharePlus.instance.share(ShareParams(text: caption));
  }

  Future<void> _shareImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String caption = appNumbersOf(
      context,
    ).text(l10n.shareText(isolatedTitle(widget.summary.title)));
    File? file;
    try {
      final String url = widget.summary.coverUrl;
      if (url.isNotEmpty) {
        try {
          await precacheImage(
            ResizeImage(
              CachedNetworkImageProvider(url),
              width: _ShareCard.posterWidth.round(),
            ),
            context,
          );
        } catch (_) {
          // The card falls back to its neutral block when the poster is
          // missing; the share still works.
        }
      }
      if (!mounted) return;
      try {
        await precacheImage(
          const AssetImage('assets/branding/logo_mark.png'),
          context,
        );
      } catch (_) {}
      if (!mounted) return;
      final Uint8List bytes = await _render(widget.summary, widget.details);
      final Directory dir = await getTemporaryDirectory();
      file = File(
        '${dir.path}/anilord-share-${widget.summary.ref.key.hashCode}.png',
      );
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      Navigator.of(context).pop();
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'image/png')],
          text: caption,
        ),
      );
    } catch (_) {
      if (mounted) {
        Navigator.of(context).pop();
        AppToast.show(context, l10n.shareFailed, kind: AppToastKind.error);
      }
    } finally {
      try {
        await file?.delete();
      } catch (_) {}
    }
  }

  /// Draws the card off screen and returns its PNG.
  Future<Uint8List> _render(AnimeSummary summary, AnimeDetails? details) async {
    final GlobalKey key = GlobalKey();
    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext context) => Positioned(
        left: -_ShareCard.width - 40,
        top: 0,
        width: _ShareCard.width,
        height: _ShareCard.height,
        child: RepaintBoundary(
          key: key,
          child: _ShareCard(summary: summary, details: details),
        ),
      ),
    );
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    overlay.insert(entry);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ui.Image image = await boundary.toImage();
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

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_busy)
              const Padding(
                padding: EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            _option(
              theme,
              scheme,
              icon: PhosphorIconsRegular.textT,
              label: l10n.shareAsText,
              onTap: _busy ? null : _shareText,
            ),
            const SizedBox(height: AppSpacing.xs),
            _option(
              theme,
              scheme,
              icon: PhosphorIconsRegular.imageSquare,
              label: _busy ? l10n.sharePreparing : l10n.shareAsImage,
              onTap: _busy ? null : _shareImage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(
    ThemeData theme,
    ColorScheme scheme, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: AppRadii.largeShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The exported card: 1080 × 1350, neutral and dark, its direction following
/// the app language.
class _ShareCard extends ConsumerWidget {
  const _ShareCard({required this.summary, this.details});

  static const double width = 1080;
  static const double height = 1350;
  static const double posterWidth = 420;
  static const double posterHeight = 630;

  final AnimeSummary summary;
  final AnimeDetails? details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = ref.watch(appNumbersProvider);
    final Color? accent = ref.watch(coverAccentProvider(summary.coverUrl)).value;
    final Color glow = accent == null
        ? AppPalette.dark.surfaceHigh
        : CoverPalette.soft(accent, Brightness.dark);
    final String meta = <String>[
      if (summary.status != AnimeStatus.unknown) _status(l10n, summary.status),
      if (summary.year != null) numbers.integer(summary.year!),
      if (summary.type != AnimeType.unknown) _type(l10n, summary.type),
    ].join(' • ');
    final String genres = summary.genres.take(3).join(' · ');

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1)),
      child: Directionality(
        textDirection: Directionality.of(context),
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                AppPalette.dark.surface,
                Color.alphaBlend(
                  glow.withValues(alpha: 0.28),
                  AppPalette.black.background,
                ),
              ],
            ),
          ),
          padding: const EdgeInsets.all(64),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned(
                        left: -80,
                        right: -80,
                        top: -60,
                        bottom: -60,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: <Color>[
                                glow.withValues(alpha: 0.4),
                                glow.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: posterWidth,
                        height: posterHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(36),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 40,
                              offset: const Offset(0, 18),
                            ),
                          ],
                        ),
                        child: AppNetworkImage(
                          url: summary.coverUrl,
                          width: posterWidth,
                          height: posterHeight,
                          radius: 36,
                          cacheWidth: posterWidth.round(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 48),
              BalancedText(
                AppTitleText.isolate(summary.title),
                textAlign: TextAlign.center,
                maxLines: 2,
                textDirection: AppTitleText.directionOf(summary.title),
                semanticsLabel: summary.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 58,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (summary.rating != null) ...<Widget>[
                    RatingStar(
                      rating: summary.rating,
                      size: 34,
                      valueStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (genres.isNotEmpty)
                      const SizedBox(width: AppSpacing.md),
                  ],
                  if (genres.isNotEmpty)
                    Flexible(
                      child: Text(
                        genres,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.72),
                          fontSize: 30,
                        ),
                      ),
                    ),
                ],
              ),
              if (meta.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Text(
                  meta,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.numeric(
                    TextStyle(
                      color: Colors.white.withValues(alpha: 0.56),
                      fontSize: 28,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Image.asset(
                    'assets/branding/logo_mark.png',
                    height: 40,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Text(
                    'Anilord',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _status(AppLocalizations l10n, AnimeStatus status) =>
      switch (status) {
        AnimeStatus.ongoing => l10n.statusOngoing,
        AnimeStatus.completed => l10n.statusCompleted,
        AnimeStatus.upcoming => l10n.statusUpcoming,
        AnimeStatus.paused => l10n.statusPaused,
        AnimeStatus.unknown => '',
      };

  static String _type(AppLocalizations l10n, AnimeType type) => switch (type) {
    AnimeType.tv => 'TV',
    AnimeType.movie => l10n.typeMovie,
    AnimeType.ova => l10n.typeOva,
    AnimeType.ona => l10n.typeOna,
    AnimeType.special => l10n.typeSpecial,
    AnimeType.unknown => '',
  };
}
