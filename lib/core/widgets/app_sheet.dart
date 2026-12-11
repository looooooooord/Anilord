import 'package:material_ui/material_ui.dart';
import 'package:wolt_modal_sheet/wolt_modal_sheet.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The app's floating sheet, dialog and menu surfaces.
///
/// Every popup in Anilord is one of these three: a sheet that floats clear of
/// the screen edges, a centred dialog for short questions, and a menu that
/// grows out of the control that opened it. All of them are
/// [WoltModalSheetRoute]s, so the barrier, the drag and the safe area behave
/// the same everywhere — including over the player.
///
/// The barrier is one soft black veil at [AppMotion.sheetBarrierAlpha]: the
/// page behind stays readable, there is no blur (a full-screen blur costs a
/// layer every frame and, over a video surface, painted black).
/// The raised card of a floating sheet, so a test or a page can find it.
const Key sheetSurfaceKey = ValueKey<String>('app-sheet-surface');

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

  /// The one veil behind every popup: black, soft, and the same over the
  /// player as over a page. Light mode dims to 45%; dark and AMOLED go to
  /// 60%, so the page stays readable but the popup surface still separates.
  static Color barrierColor(BuildContext context) => Colors.black.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark
        ? AppMotion.sheetBarrierAlphaDark
        : AppMotion.sheetBarrierAlphaLight,
  );

  /// The gap a floating popup keeps from the bottom edge: one margin, or the
  /// system inset plus a small gap when that is larger, so the gesture bar or
  /// the floating navigation bar never sits on the popup content.
  static double bottomGap(BuildContext context) {
    final double inset =
        MediaQuery.viewPaddingOf(context).bottom + AppSpacing.xs;
    return inset > AppMotion.sheetMargin ? inset : AppMotion.sheetMargin;
  }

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
    return _push<T>(
      context,
      dismissible: dismissible,
      dialog: false,
      builder: (BuildContext sheetContext) {
        final Widget surface = _AppSheetSurface(
          title: title,
          subtitle: subtitle,
          body: body,
          footer: footer,
          scrollable: scrollable,
          showHeader: showHeader,
          theme: theme,
          children: children,
        );
        // A popup that must not be dismissed also ignores the back button.
        return dismissible
            ? surface
            : PopScope(canPop: false, child: surface);
      },
    );
  }

  /// The same sheet for content that brings its own header: it still floats,
  /// dims the page and lifts with the keyboard.
  static Future<T?> raw<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool dismissible = true,
  }) {
    final ThemeData theme = Theme.of(context);
    return _push<T>(
      context,
      dismissible: dismissible,
      dialog: false,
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
    return _push<T>(
      context,
      dismissible: dismissible,
      dialog: true,
      builder: (BuildContext dialogContext) {
        final Widget surface = _AppDialogSurface(
          theme: theme,
          maxWidth: 420,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Builder(builder: builder),
        );
        return dismissible
            ? surface
            : PopScope(canPop: false, child: surface);
      },
    );
  }

  /// The same floating route for content that builds its own wolt pages, such
  /// as a page with a sticky action bar. The barrier, the transition and the
  /// root navigator stay the shared ones.
  static Future<T?> page<T>(
    BuildContext context, {
    required WoltModalSheetPageListBuilder pages,
    bool dismissible = true,
  }) {
    return _open<T>(
      context,
      pages: ValueNotifier<WoltModalSheetPageListBuilder>(pages),
      dismissible: dismissible,
      dialog: false,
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
    return _push<T>(
      context,
      dismissible: dismissible,
      dialog: true,
      builder: (BuildContext dialogContext) => _AppDialogSurface(
        theme: theme,
        maxWidth: 400,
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
            if (message != null && message.isNotEmpty) ...<Widget>[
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
                        Navigator.of(dialogContext).pop<T>(secondaryValue),
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSurfaceVariant,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsetsDirectional.symmetric(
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
                      Navigator.of(dialogContext).pop<T>(primaryValue),
                  style: FilledButton.styleFrom(
                    backgroundColor: destructive
                        ? scheme.error
                        : scheme.primary,
                    foregroundColor: destructive
                        ? scheme.onError
                        : scheme.onPrimary,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsetsDirectional.symmetric(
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
    );
  }

  /// Opens one wolt modal with the shared barrier and transition.
  static Future<T?> _push<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    required bool dismissible,
    required bool dialog,
  }) {
    return _open<T>(
      context,
      dismissible: dismissible,
      dialog: dialog,
      pages: ValueNotifier<WoltModalSheetPageListBuilder>(
        (BuildContext sheetContext) => <SliverWoltModalSheetPage>[
          SliverWoltModalSheetPage(
            hasTopBarLayer: false,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            enableDrag: !dialog && dismissible,
            resizeToAvoidBottomInset: true,
            useSafeArea: false,
            mainContentSliversBuilder: (BuildContext sheetContext) =>
                <Widget>[SliverToBoxAdapter(child: builder(sheetContext))],
          ),
        ],
      ),
    );
  }

  /// Pushes the one shared route: root navigator, soft barrier, and the wolt
  /// open and close animation that the barrier fades with.
  static Future<T?> _open<T>(
    BuildContext context, {
    required ValueNotifier<WoltModalSheetPageListBuilder> pages,
    required bool dismissible,
    required bool dialog,
  }) {
    return Navigator.of(context, rootNavigator: true).push<T>(
      WoltModalSheetRoute<T>(
        pageListBuilderNotifier: pages,
        modalBarrierColor: barrierColor(context),
        barrierDismissible: dismissible,
        showDragHandle: false,
        enableDrag: !dialog && dismissible,
        modalTypeBuilder: (BuildContext _) => dialog
            ? WoltDialogType(
                barrierDismissible: dismissible,
                transitionDuration: AppDurations.dialog,
                reverseTransitionDuration: AppDurations.dialog,
              )
            : WoltBottomSheetType(
                barrierDismissible: dismissible,
                transitionDuration: AppDurations.sheetOpen,
                reverseTransitionDuration: AppDurations.sheetClose,
                shapeBorder: const RoundedRectangleBorder(
                  borderRadius: AppRadii.sheetShape,
                ),
              ),
      ),
    );
  }
}

/// The one sheet layout: drag handle, title row, scrollable content and an
/// optional footer that stays above the keyboard. The card floats clear of the
/// page, so the veil never hides it.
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
    final EdgeInsets view = MediaQuery.viewPaddingOf(context);
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    final Widget content =
        body ??
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppMotion.sheetMargin,
        AppSpacing.md,
        AppMotion.sheetMargin,
        AppSheets.bottomGap(context) + keyboard,
      ),
      child: Material(
        key: sheetSurfaceKey,
        color: AppSheets.surfaceColor(theme),
        elevation: AppSheets.surfaceElevation(theme),
        shadowColor: Colors.black.withValues(alpha: AppMotion.sheetShadowAlpha),
        shape: AppSheets.surfaceShape(theme),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (maxHeight - view.bottom - AppSpacing.md).clamp(
              160.0,
              maxHeight,
            ),
          ),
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
      ),
    );
  }
}

/// The centred card: one padded, raised surface on the same veil.
class _AppDialogSurface extends StatelessWidget {
  const _AppDialogSurface({
    required this.theme,
    required this.child,
    required this.maxWidth,
    required this.padding,
  });

  final ThemeData theme;
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Material(
            color: AppSheets.surfaceColor(theme),
            elevation: AppSheets.surfaceElevation(theme),
            shadowColor: Colors.black.withValues(
              alpha: AppMotion.sheetShadowAlpha,
            ),
            shape: AppSheets.surfaceShape(theme),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: padding,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
