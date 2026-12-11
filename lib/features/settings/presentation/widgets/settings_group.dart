import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The one metric set of the settings: rows, icon tiles, radius and insets.
/// The home and every sub-page read these, so nothing drifts apart.
abstract final class SettingsMetrics {
  /// A row that only carries a title.
  static const double rowHeight = 62;

  /// A row that also shows its current value under the title.
  static const double rowValueHeight = 72;

  /// The soft square that holds the leading icon, the same on every row.
  static const double iconBox = 36;
  static const double iconSize = 18;

  /// The gap between the icon tile and the text.
  static const double iconGap = 14;

  static const double chevronSize = 15;

  static const double cardRadius = AppRadii.large;

  static const EdgeInsetsDirectional rowPadding =
      EdgeInsetsDirectional.fromSTEB(
    AppSpacing.md,
    AppSpacing.xs,
    AppSpacing.md,
    AppSpacing.xs,
  );

  static const EdgeInsetsDirectional dividerPadding =
      EdgeInsetsDirectional.symmetric(horizontal: AppSpacing.md);
}

/// The visual unit of the settings: a small muted section title above one
/// rounded surface holding its rows, split by hairlines.
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    required this.children,
    this.title,
    this.header,
    super.key,
  });

  final String? title;

  /// An optional block above the title, used by «حول التطبيق».
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (header != null) ...<Widget>[
            header!,
            const SizedBox(height: AppSpacing.md),
          ],
          if (title != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.xs,
                0,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Text(
                title!,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: isDark
                  ? scheme.surfaceContainerHigh
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(SettingsMetrics.cardRadius),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.16),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SettingsMetrics.cardRadius),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (int index = 0; index < children.length; index++) ...<Widget>[
                    children[index],
                    if (index != children.length - 1)
                      const SettingsDivider(),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The hairline between two settings rows: the same inset at both ends, so a
/// stack of rows always looks centred inside its card.
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: SettingsMetrics.dividerPadding,
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: scheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}

/// The soft square behind a row's icon. One size and one radius everywhere.
class SettingsIconTile extends StatelessWidget {
  const SettingsIconTile({
    required this.icon,
    this.destructive = false,
    super.key,
  });

  final IconData icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color accent = destructive ? scheme.error : scheme.onSurfaceVariant;
    return Container(
      width: SettingsMetrics.iconBox,
      height: SettingsMetrics.iconBox,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: destructive
            ? scheme.error.withValues(alpha: 0.12)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadii.medium),
      ),
      child: Icon(icon, size: SettingsMetrics.iconSize, color: accent),
    );
  }
}

/// The direction-aware chevron that closes a tappable row.
class SettingsChevron extends StatelessWidget {
  const SettingsChevron({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    return Icon(
      rtl ? PhosphorIconsRegular.caretLeft : PhosphorIconsRegular.caretRight,
      size: SettingsMetrics.chevronSize,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
    );
  }
}

/// One settings row: the soft icon tile, the title, its current value under the
/// title, then either the trailing control or a direction-aware chevron.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    required this.icon,
    required this.title,
    this.value,
    this.subtitle,
    this.footer,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.enabled = true,
    this.showChevron,
    super.key,
  });

  final IconData icon;
  final String title;

  /// The current choice, shown under the title so it reads at a glance and
  /// never competes with the title's width.
  final String? value;
  final String? subtitle;
  final Widget? footer;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool enabled;

  /// Defaults to a chevron on every tappable row without its own control.
  final bool? showChevron;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasSecondLine =
        (value != null && value!.isNotEmpty) ||
        (subtitle != null && subtitle!.isNotEmpty) ||
        footer != null;
    final bool chevron = showChevron ?? (onTap != null && trailing == null);

    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: hasSecondLine
            ? SettingsMetrics.rowValueHeight
            : SettingsMetrics.rowHeight,
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Padding(
            padding: SettingsMetrics.rowPadding,
            child: Row(
              children: <Widget>[
                SettingsIconTile(icon: icon, destructive: destructive),
                const SizedBox(width: SettingsMetrics.iconGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // The title and its value wrap instead of being cut: an
                      // Arabic label at a large font keeps every letter, and
                      // the row grows to hold it.
                      Text(
                        title,
                        softWrap: true,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: destructive ? scheme.error : scheme.onSurface,
                        ),
                      ),
                      if (value != null && value!.isNotEmpty)
                        Text(
                          value!,
                          softWrap: true,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          softWrap: true,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (footer != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.xxs),
                        footer!,
                      ],
                    ],
                  ),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.xs,
                    ),
                    child: trailing,
                  )
                else if (chevron)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.xs,
                    ),
                    child: const SettingsChevron(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The switch shared by every settings page.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: enabled ? onChanged : null,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// A row whose trailing element is a switch.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SettingsRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      enabled: enabled,
      showChevron: false,
      onTap: enabled ? () => onChanged(!value) : null,
      trailing: SettingsSwitch(
        value: value,
        enabled: enabled,
        onChanged: onChanged,
      ),
    );
  }
}

/// The title bar of a settings sub-page: the same height, the same type and the
/// same back chevron as the rest of the app.
class SettingsPageTitle extends StatelessWidget {
  const SettingsPageTitle({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;

    return Container(
      color: scheme.surface,
      child: SafeArea(
        bottom: false,
        // A minimum, not a fixed height: a large font grows the bar instead
        // of clipping its title.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: <Widget>[
              const SizedBox(width: AppSpacing.xxs),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: Icon(
                    rtl
                        ? PhosphorIconsRegular.caretRight
                        : PhosphorIconsRegular.caretLeft,
                    size: 20,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  softWrap: true,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
            ],
          ),
        ),
      ),
    );
  }
}
