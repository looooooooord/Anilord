import 'dart:async';
import 'dart:io';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_navigator.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/updates/app_update.dart';
import 'package:anilord/core/updates/app_update_download.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/settings/data/app_update_service.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// How the update card closed.
enum AppUpdateOutcome {
  /// The user asked to be reminded later.
  later,

  /// The installer was opened.
  installed,

  /// The sheet was dragged away or the backdrop was tapped.
  dismissed,
}

/// The update card: the logo, both versions, the size, the short highlights
/// and a download bar with a real percentage.
class AppUpdateSheet extends StatefulWidget {
  const AppUpdateSheet({required this.update, this.release, super.key});

  final AppUpdate update;

  /// The published release, when it could be read: it carries the size and
  /// the notes.
  final AppRelease? release;

  /// Shows the card over the whole app.
  ///
  /// The navigator's overlay is always below the navigator itself, so the card
  /// is pushed even when the caller sits above the navigator.
  static Future<AppUpdateOutcome> show({
    required AppUpdate update,
    AppRelease? release,
  }) async {
    final BuildContext? host = appNavigatorKey.currentState?.overlay?.context;
    if (host == null) return AppUpdateOutcome.dismissed;
    final AppUpdateOutcome? outcome = await AppSheets.centered<AppUpdateOutcome>(
      host,
      dismissible: !update.mandatory,
      builder: (BuildContext context) =>
          AppUpdateSheet(update: update, release: release),
    );
    return outcome ?? AppUpdateOutcome.dismissed;
  }

  @override
  State<AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends State<AppUpdateSheet> {
  bool _downloading = false;
  bool _failed = false;
  bool _ready = false;
  double? _progress;
  File? _file;
  CancelToken? _cancel;

  Future<void> _startDownload() async {
    final AppAsset? asset = widget.release?.apkAsset();
    if (asset == null) {
      await _openPage();
      return;
    }
    setState(() {
      _downloading = true;
      _failed = false;
      _progress = 0;
    });
    final CancelToken cancel = CancelToken();
    _cancel = cancel;
    try {
      final File file = await AppUpdateDownload.fetch(
        url: asset.url,
        cancel: cancel,
        fileName: asset.name.isEmpty ? 'anilord-update.apk' : asset.name,
        onProgress: (int received, int total) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _ready = true;
        _file = file;
        _progress = 1;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _failed = true;
        _progress = null;
      });
    }
  }

  Future<void> _install() async {
    final File? file = _file;
    if (file == null) return;
    final bool opened = await AppUpdateDownload.install(file);
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop<AppUpdateOutcome>(AppUpdateOutcome.installed);
      return;
    }
    await _openPage();
  }

  Future<void> _openPage() async {
    final Uri? uri = Uri.tryParse(widget.update.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (mounted) {
      Navigator.of(context).pop<AppUpdateOutcome>(AppUpdateOutcome.installed);
    }
  }

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  int? get _percent {
    final double? progress = _progress;
    if (progress == null) return null;
    return (progress * 100).round();
  }

  String _sizeText(BuildContext context, int bytes) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    if (bytes <= 0) return '';
    if (bytes >= 1024 * 1024) {
      final double value = bytes / (1024 * 1024);
      return l10n.sizeMb(
        numbers.decimal(value, fractionDigits: value >= 10 ? 0 : 1),
      );
    }
    final double value = bytes / 1024;
    return l10n.sizeKb(
      numbers.decimal(value, fractionDigits: value >= 10 ? 0 : 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String size = _sizeText(context, widget.release?.apkAsset()?.size ?? 0);
    final List<String> highlights =
        widget.release?.highlights ?? const <String>[];

    return PopScope(
      canPop: !widget.update.mandatory,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.xl,
            AppSpacing.xl,
            AppSpacing.xl,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Center(
                child: Image(
                  image: ResizeImage(
                    AssetImage('assets/branding/logo_mark.png'),
                    width: 216,
                  ),
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                widget.update.mandatory
                    ? l10n.updateRequiredTitle
                    : l10n.updateSheetTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.update.mandatory
                    ? l10n.updateRequiredBody(widget.update.version)
                    : l10n.updateSheetSubtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _VersionChip(
                      label: l10n.updateCurrentVersion,
                      value: widget.update.currentVersion,
                      muted: true,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    child: Icon(
                      AppIcons.arrowRight,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Expanded(
                    child: _VersionChip(
                      label: l10n.updateNewVersion,
                      value: widget.update.version,
                    ),
                  ),
                ],
              ),
              if (size.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      AppIcons.arrowCircleDown,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${l10n.updateSizeLabel}: $size',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.updateHighlightsTitle,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final String line
                  in highlights.isEmpty
                      ? <String>[l10n.updateHighlightsFallback]
                      : highlights)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          line,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              if (_downloading || _ready) ...<Widget>[
                ClipRRect(
                  borderRadius: AppRadii.pillShape,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 8,
                    color: scheme.primary,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _ready ? l10n.updateReadyToInstall : l10n.updateDownloadingLabel,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (_percent != null)
                      Text(
                        l10n.updateDownloadPercent(_percent!),
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (_failed) ...<Widget>[
                Text(
                  l10n.updateDownloadFailed,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              FilledButton(
                onPressed: _downloading
                    ? null
                    : _ready
                    ? _install
                    : _startDownload,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(
                  _downloading
                      ? l10n.updateDownloadingLabel
                      : _ready
                      ? l10n.updateInstallNow
                      : widget.update.mandatory
                      ? l10n.updateNowAction
                      : l10n.updateDownload,
                ),
              ),
              if (!widget.update.mandatory) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  onPressed: _downloading
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop<AppUpdateOutcome>(AppUpdateOutcome.later),
                  child: Text(l10n.updateLaterAction),
                ),
              ],
              if (_failed) ...<Widget>[
                TextButton(
                  onPressed: _startDownload,
                  child: Text(l10n.updateOpenPage),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One version, named above its number.
class _VersionChip extends StatelessWidget {
  const _VersionChip({
    required this.label,
    required this.value,
    this.muted = false,
  });

  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: muted
            ? scheme.surfaceContainerHighest
            : scheme.primary.withValues(alpha: 0.1),
        borderRadius: AppRadii.mediumShape,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: muted ? scheme.onSurfaceVariant : scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
