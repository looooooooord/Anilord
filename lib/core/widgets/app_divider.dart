import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// One hairline divider for lists, settings rows and sheets. It is thin,
/// low-contrast and indented by the same amount everywhere.
class AppDivider extends StatelessWidget {
  const AppDivider({this.indent = 0, this.endIndent = 0, super.key});

  final double indent;
  final double endIndent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: indent, end: endIndent),
      child: Divider(
        height: AppSizes.hairline,
        thickness: AppSizes.hairline,
        color: scheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}
