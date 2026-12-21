import 'package:material_ui/material_ui.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:flutter/services.dart';

/// Keeps the status and navigation bar icons legible: dark icons on light
/// surfaces, light icons on dark and black surfaces.
class SystemUiFrame extends StatelessWidget {
  const SystemUiFrame({required this.child, super.key});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final Brightness brightness = Theme.of(context).brightness;
    final Brightness iconBrightness = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: AppColors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: brightness,
        systemNavigationBarColor: AppColors.transparent,
        systemNavigationBarDividerColor: AppColors.transparent,
        systemNavigationBarIconBrightness: iconBrightness,
        systemNavigationBarContrastEnforced: false,
        systemStatusBarContrastEnforced: false,
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }
}
