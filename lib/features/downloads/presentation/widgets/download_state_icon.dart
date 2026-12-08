import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/visible_ticker.dart';
import 'package:anilord/core/widgets/app_flip_number.dart';
import 'package:anilord/features/downloads/domain/download_item.dart';

/// The one download state mark of the app.
///
/// Every place that shows where an episode stands — the episode tile, the
/// player, the details page — draws this widget, so a state always looks the
/// same: a download arrow when nothing was asked for, the live percentage in a
/// ring while it runs, a clock while it waits, a pause glyph when it is
/// paused, a check when it is on the device, and a retry arrow when it failed.
///
/// The ring owns its own animation and the switcher is keyed by the status
/// alone, so a tick of the percentage never restarts a transition.
class DownloadStateIcon extends StatelessWidget {
  const DownloadStateIcon({
    required this.item,
    this.size = 44,
    this.idleTooltip,
    this.busyTooltip,
    this.completedTooltip,
    this.pausedTooltip,
    this.waitingTooltip,
    this.failedTooltip,
    this.onIdle,
    this.onTap,
    this.onRetry,
    this.baseColor,
    this.completedColor,
    this.failedColor,
    this.trackColor,
    super.key,
  });

  final DownloadItem? item;
  final double size;
  final String? idleTooltip;
  final String? busyTooltip;
  final String? completedTooltip;
  final String? pausedTooltip;
  final String? waitingTooltip;
  final String? failedTooltip;

  /// Tapping the plain download mark.
  final VoidCallback? onIdle;

  /// Tapping any state that has a menu behind it: running, paused, waiting for
  /// Wi-Fi or finished.
  final VoidCallback? onTap;

  /// Tapping a failed mark retries the episode.
  final VoidCallback? onRetry;

  /// The neutral colour of the idle mark; defaults to the muted surface ink.
  final Color? baseColor;

  /// The colour of the finished mark; defaults to the brand accent.
  final Color? completedColor;

  final Color? failedColor;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color base = baseColor ?? scheme.onSurfaceVariant;
    final Color done = completedColor ?? scheme.primary;
    final Color failed = failedColor ?? scheme.error;
    final Color track = trackColor ?? base.withValues(alpha: 0.18);

    final DownloadItem? value = item;
    final DownloadStatus? status = value?.status;
    final Widget child = switch (status) {
      null => _button(
        icon: PhosphorIconsRegular.downloadSimple,
        tooltip: idleTooltip,
        color: base,
        onPressed: onIdle,
      ),
      DownloadStatus.queued => _tap(
        tooltip: busyTooltip,
        onTap: onTap,
        child: VisibleTicker(
          child: Icon(
            PhosphorIconsRegular.clock,
            size: size * 0.5,
            color: base,
          ).animate(onPlay: (AnimationController c) => c.repeat()).scaleXY(
            begin: 0.9,
            end: 1,
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeInOut,
          ),
        ),
      ),
      DownloadStatus.preparing => _tap(
        tooltip: busyTooltip,
        onTap: onTap,
        child: SizedBox(
          width: size * 0.5,
          height: size * 0.5,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: base,
            backgroundColor: track,
          ),
        ),
      ),
      DownloadStatus.downloading => _tap(
        tooltip: busyTooltip,
        onTap: onTap,
        child: _ring(
          context,
          value!.progress,
          glyph: null,
          progressColor: done,
          track: track,
          showPercent: true,
        ),
      ),
      DownloadStatus.paused => _tap(
        tooltip: pausedTooltip,
        onTap: onTap,
        child: _ring(
          context,
          value!.progress,
          glyph: PhosphorIconsFill.pause,
          progressColor: base,
          track: track,
        ),
      ),
      DownloadStatus.waitingForWifi => _waiting(
        tooltip: waitingTooltip,
        onTap: onTap,
        glyph: PhosphorIconsRegular.wifiSlash,
        base: base,
      ),
      DownloadStatus.waitingForNetwork => _waiting(
        tooltip: waitingTooltip,
        onTap: onTap,
        glyph: PhosphorIconsRegular.cloudSlash,
        base: base,
      ),
      DownloadStatus.waitingForCharging => _waiting(
        tooltip: waitingTooltip,
        onTap: onTap,
        glyph: PhosphorIconsRegular.plug,
        base: base,
      ),
      DownloadStatus.waitingForBattery => _waiting(
        tooltip: waitingTooltip,
        onTap: onTap,
        glyph: PhosphorIconsRegular.batteryLow,
        base: base,
      ),
      DownloadStatus.waitingForStorage => _waiting(
        tooltip: waitingTooltip,
        onTap: onTap,
        glyph: PhosphorIconsRegular.hardDrives,
        base: base,
      ),
      DownloadStatus.completed => _button(
        icon: PhosphorIconsFill.checkCircle,
        tooltip: completedTooltip,
        color: done,
        onPressed: onTap,
      ),
      DownloadStatus.cancelled => _button(
        icon: PhosphorIconsRegular.warningOctagon,
        tooltip: failedTooltip,
        color: failed,
        onPressed: onRetry ?? onTap,
      ),
      DownloadStatus.failed => _button(
        icon: PhosphorIconsRegular.arrowClockwise,
        tooltip: failedTooltip,
        color: failed,
        onPressed: onRetry ?? onTap,
      ),
    };

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: AppCurves.standard,
        switchOutCurve: AppCurves.standard,
        transitionBuilder: (Widget child, Animation<double> animation) =>
            FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.86, end: 1).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                ),
                child: child,
              ),
            ),
        child: KeyedSubtree(
          key: ValueKey<String>('download:${status?.name ?? 'idle'}'),
          child: child,
        ),
      ),
    );
  }

  Widget _button({
    required IconData icon,
    required String? tooltip,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      iconSize: size * 0.53,
      icon: Icon(icon, color: color),
    );
  }

  /// A waiting mark is a dash with the reason drawn beside it: the ring would
  /// suggest bytes are moving, and they are not.
  Widget _waiting({
    required String? tooltip,
    required IconData glyph,
    required Color base,
    VoidCallback? onTap,
  }) {
    return _tap(
      tooltip: tooltip,
      onTap: onTap,
      child: Icon(glyph, size: size * 0.5, color: base),
    );
  }

  Widget _tap({
    required String? tooltip,
    required Widget child,
    VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: child),
        ),
      ),
    );
  }

  /// The ring is drawn from an animated value, so two ticks close together
  /// glide into each other instead of jumping.
  Widget _ring(
    BuildContext context,
    double progress, {
    required IconData? glyph,
    required Color progressColor,
    required Color track,
    bool showPercent = false,
  }) {
    final double target = progress.clamp(0.0, 1.0);
    // The number is the real figure, not a frame of the ring's animation, so
    // it is built once and handed to the builder: a tick of the ring never
    // rebuilds or re-animates it.
    final int percent = (progress * 100).clamp(0, 100).round();
    final Widget? label = glyph != null || !showPercent
        ? null
        : AppFlipNumber(
            value: percent,
            style: TextStyle(
              fontSize: size * 0.3,
              height: 1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: progressColor,
            ),
          );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: const Duration(milliseconds: 420),
      curve: Curves.linear,
      child: label,
      builder: (BuildContext context, double value, Widget? child) {
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SizedBox(
                width: size,
                height: size,
                child: CircularProgressIndicator(
                  value: value,
                  strokeWidth: 2.4,
                  strokeCap: StrokeCap.round,
                  color: progressColor,
                  backgroundColor: track,
                ),
              ),
              if (glyph != null)
                Icon(glyph, size: size * 0.3, color: progressColor)
              else
                ?child,
            ],
          ),
        );
      },
    );
  }
}
