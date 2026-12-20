import 'dart:ui';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// The app's floating sheet, dialog and menu surfaces.
///
/// Every popup in Anilord is one of these three: a sheet that floats clear of
/// the screen edges above the navigation bar, a centred dialog for short
/// questions, and a menu that grows out of the control that opened it.
abstract final class AppSheets {
  /// The raised surface of every popup: never the page colour, so a sheet or a
  /// dialog reads as floating above the page instead of touching it.
  static Color surfaceColor(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    return theme.brightness == Brightness.dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;
  }

  /// That surface's shape: rounded on every corner, with a hairline on the dark
  /// appearances where a shadow cannot separate it from the page.
  static RoundedRectangleBorder surfaceShape(ThemeData theme) {
    final ColorScheme scheme = theme.colorScheme;
    return RoundedRectangleBorder(
      borderRadius: AppRadii.sheetShape,
      side: theme.brightness == Brightness.dark
          ? BorderSide(
              color: scheme.outlineVariant.withValues(
                alpha: AppMotion.sheetBorderAlpha,
              ),
            )
          : BorderSide.none,
    );
  }

  /// The lift a light surface casts; dark surfaces keep a flat, hairline edge.
  static double surfaceElevation(ThemeData theme) =>
      theme.brightness == Brightness.dark ? 0 : AppMotion.sheetElevation;

  /// A floating bottom sheet on the root navigator.
  ///
  /// It keeps [AppMotion.sheetMargin] from the sides and the bottom, lifts
  /// with the keyboard, scrolls when its content is tall and can be dragged
  /// back down. The same [title] row opens every sheet, so they read as one
  /// system.
  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    String? subtitle,
    Widget? body,
    List<Widget> children = const <Widget>[],
    Widget? footer,
    bool scrollable = true,
    bool dismissible = true,
    bool showHeader = true,
  }) {
    final ThemeData theme = Theme.of(context);
    return Navigator.of(context, rootNavigator: true).push<T>(
      AppSheetRoute<T>(
        barrierDismissible: dismissible,
        builder: (BuildContext sheetContext) => _AppSheetSurface(
          title: title,
          subtitle: subtitle,
          body: body,
          footer: footer,
          scrollable: scrollable,
          showHeader: showHeader,
          theme: theme,
          children: children,
        ),
      ),
    );
  }

  /// The same sheet for content that brings its own header: it still floats,
  /// dims and blurs the page and lifts with the keyboard.
  static Future<T?> raw<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool dismissible = true,
  }) {
    final ThemeData theme = Theme.of(context);
    return Navigator.of(context, rootNavigator: true).push<T>(
      AppSheetRoute<T>(
        barrierDismissible: dismissible,
        builder: (BuildContext sheetContext) => _AppSheetSurface(
          title: '',
          subtitle: null,
          body: Builder(builder: builder),
          footer: null,
          scrollable: false,
          showHeader: false,
          theme: theme,
          children: const <Widget>[],
        ),
      ),
    );
  }

  /// The same floating surface, centred on the screen instead of docked to the
  /// bottom: for a short, self-contained task that should not cover the page.
  static Future<T?> centered<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool dismissible = true,
  }) {
    final ThemeData theme = Theme.of(context);
    return showGeneralDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: dismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: AppMotion.sheetBarrierAlpha),
      transitionDuration: AppDurations.dialog,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return PopScope(
              canPop: dismissible,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Material(
                      color: AppSheets.surfaceColor(theme),
                      elevation: AppSheets.surfaceElevation(theme),
                      shadowColor: Colors.black.withValues(
                        alpha: AppMotion.sheetShadowAlpha,
                      ),
                      shape: AppSheets.surfaceShape(theme),
                      clipBehavior: Clip.antiAlias,
                      child: Builder(builder: builder),
                    ),
                  ),
                ),
              ),
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) => FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: AppCurves.standard,
            ),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1).animate(
                CurvedAnimation(parent: animation, curve: AppCurves.standard),
              ),
              child: child,
            ),
          ),
    );
  }

  /// A centred dialog for a short question and its answer.
  static Future<T?> dialog<T>(
    BuildContext context, {
    required String title,
    String? message,
    Widget? content,
    required String primaryLabel,
    T? primaryValue,
    String? secondaryLabel,
    T? secondaryValue,
    bool destructive = false,
    bool dismissible = true,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return showGeneralDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: dismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: AppMotion.sheetBarrierAlpha),
      transitionDuration: AppDurations.dialog,
      pageBuilder:
          (
            BuildContext dialogContext,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return PopScope(
              canPop: dismissible,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Material(
                      color: AppSheets.surfaceColor(theme),
                      elevation: AppSheets.surfaceElevation(theme),
                      shadowColor: Colors.black.withValues(
                        alpha: AppMotion.sheetShadowAlpha,
                      ),
                      shape: AppSheets.surfaceShape(theme),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          AppSpacing.xl,
                          AppSpacing.xl,
                          AppSpacing.xl,
                          AppSpacing.md,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (message != null &&
                                message.isNotEmpty) ...<Widget>[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                message,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (content != null) ...<Widget>[
                              const SizedBox(height: AppSpacing.md),
                              content,
                            ],
                            const SizedBox(height: AppSpacing.lg),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: <Widget>[
                                if (secondaryLabel != null)
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dialogContext)
                                            .pop<T>(secondaryValue),
                                    style: TextButton.styleFrom(
                                      foregroundColor: scheme.onSurfaceVariant,
                                      minimumSize: const Size(0, 42),
                                      padding:
                                          const EdgeInsetsDirectional.symmetric(
                                            horizontal: AppSpacing.md,
                                          ),
                                      textStyle: theme.textTheme.labelLarge,
                                    ),
                                    child: Text(secondaryLabel),
                                  ),
                                if (secondaryLabel != null)
                                  const SizedBox(width: AppSpacing.xs),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext)
                                          .pop<T>(primaryValue),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: destructive
                                        ? scheme.error
                                        : scheme.primary,
                                    foregroundColor: destructive
                                        ? scheme.onError
                                        : scheme.onPrimary,
                                    minimumSize: const Size(0, 42),
                                    padding:
                                        const EdgeInsetsDirectional.symmetric(
                                          horizontal: AppSpacing.lg,
                                        ),
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: AppRadii.pillShape,
                                    ),
                                    textStyle: theme.textTheme.labelLarge,
                                  ),
                                  child: Text(primaryLabel),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
      transitionBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            final Animation<double> curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(
                  begin: AppMotion.dialogScaleFrom,
                  end: 1,
                ).animate(curved),
                child: child,
              ),
            );
          },
    );
  }
}

/// The route behind every sheet: floating margins, a keyboard that pushes the
/// sheet up, a dimmed blurred backdrop, and a quicker exit than entrance.
class AppSheetRoute<T> extends ModalSheetRoute<T> {
  AppSheetRoute({
    required super.builder,
    super.barrierDismissible,
    super.settings,
  }) : super(
         swipeDismissible: true,
         barrierColor: Colors.transparent,
         transitionDuration: AppDurations.sheetOpen,
         transitionCurve: AppCurves.sheet,
         swipeDismissSensitivity: const SwipeDismissSensitivity(
           minFlingVelocityRatio: 2,
           dismissalOffset: SheetOffset.proportionalToViewport(0.35),
         ),
         barrierBuilder: (ModalRoute<T> route, VoidCallback onDismiss) {
           return Stack(
             children: <Widget>[
               Positioned.fill(
                 child: IgnorePointer(
                   child: BackdropFilter(
                     filter: ImageFilter.blur(
                       sigmaX: AppMotion.sheetBarrierBlur,
                       sigmaY: AppMotion.sheetBarrierBlur,
                     ),
                     child: const SizedBox.expand(),
                   ),
                 ),
               ),
               Positioned.fill(
                 child: ModalBarrier(
                   color: Colors.black.withValues(
                     alpha: AppMotion.sheetBarrierAlpha,
                   ),
                   dismissible: route.barrierDismissible,
                   onDismiss: onDismiss,
                 ),
               ),
             ],
           );
         },
       );

  @override
  Duration get reverseTransitionDuration => AppDurations.sheetClose;

  @override
  Widget buildViewport(BuildContext context, Widget child) {
    final EdgeInsets padding = MediaQuery.viewPaddingOf(context);
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SheetViewport(
      padding: EdgeInsets.fromLTRB(
        AppMotion.sheetMargin,
        padding.top + AppMotion.sheetMargin,
        AppMotion.sheetMargin,
        padding.bottom + AppMotion.sheetMargin + keyboard,
      ),
      child: child,
    );
  }
}

/// The one sheet layout: drag handle, title row, scrollable content and an
/// optional footer that stays above the keyboard.
class _AppSheetSurface extends StatelessWidget {
  const _AppSheetSurface({
    required this.title,
    required this.subtitle,
    required this.body,
    required this.children,
    required this.footer,
    required this.scrollable,
    required this.showHeader,
    required this.theme,
  });

  final String title;
  final String? subtitle;
  final Widget? body;
  final List<Widget> children;
  final Widget? footer;
  final bool scrollable;
  final bool showHeader;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = theme.colorScheme;
    final double maxHeight =
        MediaQuery.sizeOf(context).height * AppMotion.sheetMaxHeightFactor;

    final Widget content =
        body ??
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );

    return Sheet(
      snapGrid: const SheetSnapGrid.single(snap: SheetOffset(1)),
      decoration: MaterialSheetDecoration(
        size: SheetSize.fit,
        color: AppSheets.surfaceColor(theme),
        elevation: AppSheets.surfaceElevation(theme),
        shadowColor: Colors.black.withValues(alpha: AppMotion.sheetShadowAlpha),
        shape: AppSheets.surfaceShape(theme),
        clipBehavior: Clip.antiAlias,
      ),
      scrollConfiguration: scrollable
          ? const SheetScrollConfiguration()
          : SheetScrollConfiguration.disabled,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showHeader) ...<Widget>[
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(top: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.28),
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else
              const SizedBox(height: AppSpacing.sm),
            if (scrollable)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.only(
                    bottom: AppSpacing.sm,
                  ),
                  child: content,
                ),
              )
            else
              Flexible(child: content),
            if (footer != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: footer,
              )
            else
              const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
