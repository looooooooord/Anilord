import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// A subtle badge for a saved title whose catalogue is no longer shipped.
/// The user's library, progress and downloads stay intact.
class UnavailableBadge extends StatelessWidget {
  const UnavailableBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
        vertical: compact ? 2 : AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: AppRadii.pillShape,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Text(
        AppLocalizations.of(context).contentUnavailable,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
