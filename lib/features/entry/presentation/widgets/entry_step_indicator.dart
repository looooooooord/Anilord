import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// One step indicator shared by the first-run setup and the registration flow.
class EntryStepIndicator extends StatelessWidget {
  const EntryStepIndicator({
    required this.value,
    required this.total,
    this.label,
    super.key,
  });

  final int value;
  final int total;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double ratio = total <= 0 ? 0 : (value / total).clamp(0.0, 1.0);
    return Row(
      children: <Widget>[
        Expanded(
          child: ClipRRect(
            borderRadius: AppRadii.pillShape,
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 3,
              backgroundColor: scheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
            ),
          ),
        ),
        if (label != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Text(
            label!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
