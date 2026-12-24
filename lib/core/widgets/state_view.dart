import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Shared empty/offline/error state drawn with the transparent logo mark.
enum StateViewVariant {
  empty,
  offline,
  noResults,
  error,
  unavailable,
  permission,
  maintenance,
  loading,
}

enum StateViewSize { full, section, compact }

class StateView extends StatelessWidget {
  const StateView({
    required this.variant,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
    this.size = StateViewSize.full,
    super.key,
  });

  final StateViewVariant variant;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final StateViewSize size;

  double get _logoSize => switch (size) {
        StateViewSize.full => 80,
        StateViewSize.section => 56,
        StateViewSize.compact => 44,
      };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: _logoSize,
                height: _logoSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    Image.asset(
                      'assets/branding/logo_mark.png',
                      width: _logoSize,
                      height: _logoSize,
                      color: muted.withValues(alpha: 0.35),
                      colorBlendMode: BlendMode.srcIn,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: _badge(variant, theme),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (description != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  description!,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (actionLabel != null && onAction != null) ...<Widget>[
                const SizedBox(height: AppSpacing.lg),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(StateViewVariant v, ThemeData theme) {
    final IconData icon = switch (v) {
      StateViewVariant.empty => AppIcons.plus,
      StateViewVariant.offline => AppIcons.wifiSlash,
      StateViewVariant.noResults => AppIcons.magnifyingGlass,
      StateViewVariant.error => AppIcons.warning,
      StateViewVariant.unavailable => AppIcons.trash,
      StateViewVariant.permission => AppIcons.lock,
      StateViewVariant.maintenance => AppIcons.gearSix,
      StateViewVariant.loading => AppIcons.arrowsClockwise,
    };
    final Color color = v == StateViewVariant.error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 14, color: color),
    );
  }
}
