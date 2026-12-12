import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The one loading mark of the app: a small spinner, centred inside the
/// content area of the screen that is still reading.
///
/// It never covers the screen, never takes a tap and never sits above the
/// navigation dock: it is one boxless child of the page's own scroll view, so
/// the dock, the header and the pull-to-refresh keep working while it shows.
/// When the read ends — with cards, an empty answer, a failure or a timeout —
/// the caller simply stops drawing it.
class InlineLoading extends StatelessWidget {
  const InlineLoading({this.padding = const EdgeInsets.all(AppSpacing.xl), super.key});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
