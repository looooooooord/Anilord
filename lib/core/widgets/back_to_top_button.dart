import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/tab_scroll_hub.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/motion.dart';

/// The small tonal button that appears once the current tab is more than a
/// screen and a half deep, above the navigation bar.
class BackToTopButton extends StatelessWidget {
  const BackToTopButton({required this.hub, super.key});

  final ScrollTopHub hub;

  static final ValueNotifier<bool> _neverDeep = ValueNotifier<bool>(false);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Duration duration = motionDuration(
      context,
      const Duration(milliseconds: 180),
    );

    return AnimatedBuilder(
      animation: hub,
      builder: (BuildContext context, Widget? child) {
        final ScrollTopHandle? handle = hub.current;
        return ValueListenableBuilder<bool>(
          key: ValueKey<AppTab>(hub.active.value),
          valueListenable: handle?.deep ?? _neverDeep,
          builder: (BuildContext context, bool deep, Widget? child) {
            return IgnorePointer(
              ignoring: !deep,
              child: AnimatedScale(
                scale: deep ? 1 : 0.85,
                duration: duration,
                curve: AppCurves.standard,
                child: AnimatedOpacity(
                  opacity: deep ? 1 : 0,
                  duration: duration,
                  child: Material(
                    color: scheme.surfaceContainerHigh,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: handle?.scrollToTop,
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Tooltip(
                          message: AppLocalizations.of(context).backToTop,
                          child: Icon(
                            PhosphorIconsRegular.arrowUp,
                            size: 20,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
