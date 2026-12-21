import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';


/// A muted group heading that separates the three settings areas: watching,
/// app, and more. Section cards below it keep their own smaller titles.
class SettingsGroupHeader extends StatelessWidget {
  const SettingsGroupHeader({
    required this.title,
    this.first = false,
    super.key,
  });

  final String title;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xs,
        first ? 0 : AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// The visual unit of the settings: a small muted section title above one
/// rounded surface holding its rows, split by indented hairlines.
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
        children: [
          if (header != null) ...[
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
              borderRadius: AppRadii.largeShape,
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.16),
              ),
            ),
            child: ClipRRect(
              borderRadius: AppRadii.largeShape,
              child: Column(
                children: [
                  for (int index = 0; index < children.length; index++) ...[
                    children[index],
                    if (index != children.length - 1) const SettingsDivider(),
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

/// The hairline between two settings rows, indented after the leading icon.
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.md + 32 + AppSpacing.sm,
      ),
      child: Divider(
        height: 0.5,
        thickness: 0.5,
        color: scheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}

/// One settings row: the tinted icon tile, the title, then either the current
/// value with a direction-aware chevron, or a switch.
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
    super.key,
  });

  final IconData icon;
  final String title;
  final String? value;
  final String? subtitle;
  final Widget? footer;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool showChevron = onTap != null && trailing == null;
    // Icon tiles are neutral; only a destructive action borrows the error
    // red. The brand red is reserved for active states, never for chrome.
    final Color accent = destructive ? scheme.error : scheme.onSurfaceVariant;
    final Color tile = destructive
        ? scheme.error.withValues(alpha: 0.12)
        : scheme.surfaceContainerHighest;

    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.sm + AppSpacing.xxs,
            AppSpacing.md,
            AppSpacing.sm + AppSpacing.xxs,
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tile,
                  borderRadius: BorderRadius.circular(AppRadii.small),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: destructive ? scheme.error : scheme.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (footer != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      footer!,
                    ],
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.sm,
                  ),
                  child: Text(
                    value!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              if (trailing != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.xs,
                  ),
                  child: trailing,
                ),
              if (showChevron)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.xs,
                  ),
                  child: Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? AppIcons.caretLeft
                        : AppIcons.caretRight,
                    size: 15,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                  ),
                ),
            ],
          ),
        ),
      ),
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
      trailing: Switch(
        value: value,
        onChanged: enabled ? onChanged : null,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}
