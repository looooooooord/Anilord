import 'package:material_ui/material_ui.dart';

/// The content slot of the entry stage while it is in its splash state: the
/// static first frame is only the stage background and the centred logo that
/// [EntryShell] draws. Nothing animates or loads here.
class EntrySplashPage extends StatelessWidget {
  const EntrySplashPage({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
