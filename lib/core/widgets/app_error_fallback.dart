import 'package:anilord/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// The last frame the app can draw: the brand mark on the app's own surface,
/// never Flutter's grey or red error screen.
class AppErrorFallback extends StatelessWidget {
  const AppErrorFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppColors.charcoalSurface,
        child: Center(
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
