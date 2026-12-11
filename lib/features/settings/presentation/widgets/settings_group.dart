import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The one metric set of the settings. The home and every sub-page read these,
/// so the list never drifts apart.
abstract final class SettingsMetrics {
  /// Every row is at least this high, so a tap is never a small target.
  static const double rowHeight = 56;

  /// A row that also carries a subtitle or a footer.
  static const double rowValueHeight = 64;

  static const double iconSize = 22;

  /// The gap between the icon and the title.
  static const double iconGap = 14;

  static const double chevronSize = 16;

  /// Where a divider starts, so it lines up under the title: inset by the icon
  /// and the gap, not by the whole row.
  static const double dividerStart = AppSpacing.md + iconSize + iconGap;

  static const EdgeInsetsDirectional rowPadding =
      EdgeInsetsDirectional.fromSTEB(
    AppSpacing.md,
    AppSpacing.xs,
    AppSpacing.md,
    AppSpacing.xs,
  );
}

/// A calm section of the settings list: a small muted title, then rows sitting
/// directly on the page with hairlines between them. No card, no box.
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
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xxs,
              ),
              child: Text(
                title!,
                maxLines: 2,
                softWrap: true,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          for (int index = 0; index < children.length; index++) ...<Widget>[
            children[index],
            if (index != children.length - 1) const SettingsDivider(),
          ],
        ],
      ),
    );
  }
}

/// The hairline between two rows. It starts under the title and ends at the
/// row's trailing margin, so it reads as a list, not a table.
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: SettingsMetrics.dividerStart,
        end: AppSpacing.md,
      ),
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: scheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}

/// The leading icon of a row: a plain line icon on the page, with no tile and
/// no tint. Kept as a class so every row shares one size and colour.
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
    return SizedBox(
      width: SettingsMetrics.iconSize,
      height: SettingsMetrics.iconSize,
      child: Icon(
        icon,
        size: SettingsMetrics.iconSize,
        color: destructive
            ? scheme.error
            : scheme.onSurfaceVariant.withValues(alpha: 0.9),
      ),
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
      color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
    );
  }
}

/// One settings row: line icon, name, its current value in muted text, then a
/// direction-aware chevron or the row's own control. The press state is a soft
/// neutral ink, never the brand colour.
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

  /// The current choice, on the trailing side of the row.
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
        (subtitle != null && subtitle!.isNotEmpty) || footer != null;
    final bool chevron = showChevron ?? (onTap != null && trailing == null);
    final bool hasValue = value != null && value!.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        splashColor: scheme.onSurface.withValues(alpha: 0.04),
        highlightColor: scheme.onSurface.withValues(alpha: 0.03),
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: hasSecondLine
                  ? SettingsMetrics.rowValueHeight
                  : SettingsMetrics.rowHeight,
              minWidth: 48,
            ),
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
                        Text(
                          title,
                          softWrap: true,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: destructive ? scheme.error : scheme.onSurface,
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
                  if (hasValue) ...<Widget>[
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        value!,
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        softWrap: true,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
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
                  style: theme.textTheme.titleLarge?.copyWith(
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
