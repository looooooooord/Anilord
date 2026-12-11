import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The three width classes every screen lays out for. They come from the
/// available width only: no device model is ever detected, so split-screen, a
/// foldable and a resized desktop window all work the same way.
enum AppWindowSize { compact, medium, expanded }

/// One place for every breakpoint and every width cap in the app.
abstract final class AppBreakpoints {
  /// Phones. The phone design is unchanged below this width.
  static const double medium = 600;

  /// Tablets held upright, and everything wider.
  static const double expanded = 840;

  /// Widest a full page grows before it centers itself.
  static const double contentMaxWidth = 1180;

  /// Widest a form, an auth page or a dialog grows.
  static const double formMaxWidth = 480;

  /// Widest a reading column of rows grows.
  static const double listMaxWidth = 720;

  /// Widest the player's side panel and its overlays grow.
  static const double panelMaxWidth = 420;

  static AppWindowSize sizeOf(double width) {
    if (width >= expanded) return AppWindowSize.expanded;
    if (width >= medium) return AppWindowSize.medium;
    return AppWindowSize.compact;
  }

  static AppWindowSize of(BuildContext context) =>
      sizeOf(MediaQuery.sizeOf(context).width);

  /// A wide tablet gets the standing rail; a phone — portrait or landscape —
  /// keeps the floating dock.
  static const double railBreakpoint = 840;

  static bool usesSideRail(double width) => width >= railBreakpoint;

  static bool usesSideRailOf(BuildContext context) =>
      usesSideRail(MediaQuery.sizeOf(context).width);

  /// A wide, short window: a tablet on its side, or any landscape page.
  static bool isWideLandscape(Size size) =>
      size.width >= expanded && size.width > size.height;

  /// Posters per row. A phone keeps exactly three; wider pages add columns so
  /// a poster never grows past a comfortable size.
  static int posterColumns(double width) {
    if (width < medium) return 3;
    return (width / 180).floor().clamp(4, 8);
  }

  /// Statistic cards per row: 2 on a phone, 4 or more from a tablet up.
  static int statColumns(double width) {
    if (width < medium) return 2;
    return (width / 210).floor().clamp(3, 6);
  }
}

/// Centers a page inside [maxWidth] once the window is wider than the design,
/// so a tablet does not stretch a phone layout across 1200 pixels.
class AdaptiveContent extends StatelessWidget {
  const AdaptiveContent({
    required this.child,
    this.maxWidth = AppBreakpoints.contentMaxWidth,
    super.key,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// A padding that grows with the window, keeping content off the edges on
/// wide pages without changing the phone insets.
EdgeInsetsDirectional adaptivePagePadding(double width) {
  final double side = switch (AppBreakpoints.sizeOf(width)) {
    AppWindowSize.compact => AppSpacing.md,
    AppWindowSize.medium => AppSpacing.xl,
    AppWindowSize.expanded => AppSpacing.xxl,
  };
  return EdgeInsetsDirectional.fromSTEB(side, AppSpacing.xs, side, 0);
}
