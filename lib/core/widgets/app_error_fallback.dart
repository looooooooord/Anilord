import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_palette.dart';

/// The last frame the app can draw: the brand mark on the app's own surface,
/// never Flutter's grey or red error screen.
class AppErrorFallback extends StatelessWidget {
  const AppErrorFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppPalette.dark.background,
        child: const Center(
          child: Image(
            image: AssetImage('assets/branding/logo_mark.png'),
            width: 96,
            height: 96,
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}
