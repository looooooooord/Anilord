import 'package:material_ui/material_ui.dart';

import 'package:anilord/features/privacy/presentation/privacy_section.dart';

import 'package:anilord/core/widgets/floating_nav_bar.dart';

/// A tab screen: a clean surface with a single, large title in a modern app
/// bar, inset at the bottom so content never hides behind the floating bar.
class SectionScaffold extends StatelessWidget {
  const SectionScaffold({required this.title, this.child, super.key});

  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const <Widget>[IncognitoIndicator()],
      ),
      body: Padding(
        padding: EdgeInsetsDirectional.only(
          bottom: FloatingNavBar.reservedHeight(context),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
