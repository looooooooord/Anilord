import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// How an [AppButton] is painted. One set for the whole app, so a primary
/// action always looks the same whatever screen opens it.
enum AppButtonVariant { primary, tonal, outline, text }

/// One label button of the app.
///
/// The label wraps onto a second line instead of being cut: no short action
/// name ever loses a letter, and a button grows with the device font size
/// instead of clipping it.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;

  /// Fills the width it is given; a row of actions uses this.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool enabled = onPressed != null;

    final Widget child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18),
          const SizedBox(width: AppSpacing.xs),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            softWrap: true,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge,
          ),
        ),
      ],
    );

    final ButtonStyle style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
      padding: const WidgetStatePropertyAll<EdgeInsetsDirectional>(
        EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
      ),
      shape: const WidgetStatePropertyAll<OutlinedBorder>(
        StadiumBorder(),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle?>(
        theme.textTheme.labelLarge,
      ),
    );

    final Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: onPressed,
        style: style.copyWith(
          backgroundColor: WidgetStatePropertyAll<Color?>(scheme.primary),
          foregroundColor: WidgetStatePropertyAll<Color?>(scheme.onPrimary),
        ),
        child: child,
      ),
      AppButtonVariant.tonal => FilledButton(
        onPressed: onPressed,
        style: style.copyWith(
          backgroundColor: WidgetStatePropertyAll<Color?>(
            scheme.surfaceContainerHighest,
          ),
          foregroundColor: WidgetStatePropertyAll<Color?>(scheme.onSurface),
        ),
        child: child,
      ),
      AppButtonVariant.outline => OutlinedButton(
        onPressed: onPressed,
        style: style.copyWith(
          foregroundColor: WidgetStatePropertyAll<Color?>(scheme.onSurface),
          side: WidgetStatePropertyAll<BorderSide?>(
            BorderSide(color: scheme.outlineVariant),
          ),
        ),
        child: child,
      ),
      AppButtonVariant.text => TextButton(
        onPressed: onPressed,
        style: style.copyWith(
          foregroundColor: WidgetStatePropertyAll<Color?>(
            scheme.onSurfaceVariant,
          ),
        ),
        child: child,
      ),
    };

    if (!enabled) return Opacity(opacity: 0.55, child: button);
    return button;
  }
}

/// One action of an [AppActionRow].
@immutable
class AppAction {
  const AppAction({
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
}

/// Two or more actions side by side while they fit, stacked when they do not.
///
/// Every label is measured with the live text scale before the row is built, so
/// a wide device font or a narrow phone turns the actions into full-width
/// buttons instead of cutting a word. This is the one place that decides.
class AppActionRow extends StatelessWidget {
  const AppActionRow({
    required this.actions,
    this.spacing = AppSpacing.sm,
    super.key,
  });

  final List<AppAction> actions;
  final double spacing;

  /// The width one button needs for its whole label on one line: its own
  /// padding, its icon and the measured text.
  double _needed(BuildContext context, AppAction action) {
    final TextStyle style =
        Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    final TextPainter painter = TextPainter(
      text: TextSpan(text: action.label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double text = painter.width;
    painter.dispose();
    final double icon = action.icon == null ? 0 : 18 + AppSpacing.xs;
    return text + icon + AppSpacing.md * 2;
  }

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    if (actions.length == 1) return _button(actions.single);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        double needed = spacing * (actions.length - 1);
        for (final AppAction action in actions) {
          needed += _needed(context, action);
        }
        final bool row = constraints.maxWidth >= needed;
        if (!row) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int index = 0; index < actions.length; index++) ...<Widget>[
                if (index > 0) SizedBox(height: spacing),
                _button(actions[index]),
              ],
            ],
          );
        }
        return Row(
          children: <Widget>[
            for (int index = 0; index < actions.length; index++) ...<Widget>[
              if (index > 0) SizedBox(width: spacing),
              Expanded(child: _button(actions[index])),
            ],
          ],
        );
      },
    );
  }

  Widget _button(AppAction action) => AppButton(
    label: action.label,
    icon: action.icon,
    variant: action.variant,
    onPressed: action.onPressed,
  );
}
