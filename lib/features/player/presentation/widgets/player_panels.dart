import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/theme/app_tokens.dart';

/// The side panel of the player: one solid, softly graded surface that slides
/// in from the end side. It never blurs the picture behind it, so scrolling it
/// costs nothing.
class PlayerSidePanel extends StatelessWidget {
  const PlayerSidePanel({
    required this.title,
    required this.onClose,
    required this.children,
    super.key,
  });

  final String title;
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double width = (MediaQuery.sizeOf(context).width * 0.42).clamp(
      300.0,
      420.0,
    );

    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        width: width,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: <Color>[Color(0xE6000000), Color(0xFF000000)],
          ),
          borderRadius: BorderRadiusDirectional.horizontal(
            start: Radius.circular(AppRadii.extraLarge),
          ),
        ),
        child: SafeArea(
          left: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.xxs,
                  AppSpacing.xxs,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        onPressed: onClose,
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        icon: const Icon(
                          PhosphorIconsRegular.x,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.xl,
                  ),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One titled block of the panel. The current value sits at the far end of the
/// title, so the panel always says what is chosen now.
class PlayerPanelSection extends StatelessWidget {
  const PlayerPanelSection({
    required this.title,
    required this.children,
    this.value,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xxs),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white.withValues(alpha: 0.6),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (value != null && value!.isNotEmpty)
                  Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// One line of a panel section, on a 48dp target.
class PlayerPanelOption extends StatelessWidget {
  const PlayerPanelOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.mediumShape,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              trailing ??
                  (selected
                      ? Icon(
                          PhosphorIconsFill.check,
                          size: 18,
                          color: scheme.primary,
                        )
                      : const SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayerPanelSwatch extends StatelessWidget {
  const PlayerPanelSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: 48,
      height: 48,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Center(
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : Colors.white.withValues(alpha: 0.3),
                width: selected ? 2 : 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerPanelChips extends StatelessWidget {
  const PlayerPanelChips({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: children,
    );
  }
}

class PlayerPanelChip extends StatelessWidget {
  const PlayerPanelChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.pillShape,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : Colors.white.withValues(alpha: 0.12),
          borderRadius: AppRadii.pillShape,
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? scheme.onPrimary : Colors.white70,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// One tool on the player's tool rail.
@immutable
class PlayerTool {
  const PlayerTool({
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.label,
  }) : assert(icon != null || label != null);

  final IconData? icon;

  /// A short value instead of an icon, such as the current speed.
  final String? label;
  final String tooltip;
  final VoidCallback onPressed;
}

/// The bottom tool rail: one 48dp target per tool, and a «More» target when the
/// screen cannot hold them all. Nothing is ever clipped or made smaller.
class PlayerToolRail extends StatelessWidget {
  const PlayerToolRail({
    required this.tools,
    required this.moreTooltip,
    required this.onMore,
    super.key,
  });

  final List<PlayerTool> tools;
  final String moreTooltip;
  final VoidCallback onMore;

  static const double slot = 48;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // A Row hands its children an unbounded width, and an infinite one has
        // no slot count: take the room the tools actually need in that case.
        // Without this the floor() below threw and the whole chrome was
        // replaced by the app error frame.
        final double room = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : slot * (tools.length + 1);
        final int slots = (room / slot).floor();
        if (tools.length <= slots) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final PlayerTool tool in tools) _button(tool),
            ],
          );
        }
        final int visible = (slots - 1).clamp(0, tools.length);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final PlayerTool tool in tools.take(visible)) _button(tool),
            SizedBox(
              width: slot,
              height: slot,
              child: IconButton(
                onPressed: onMore,
                tooltip: moreTooltip,
                iconSize: 22,
                color: Colors.white,
                constraints: const BoxConstraints(
                  minWidth: slot,
                  minHeight: slot,
                ),
                icon: const Icon(PhosphorIconsRegular.dotsThreeOutline),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _button(PlayerTool tool) {
    return SizedBox(
      width: slot,
      height: slot,
      child: IconButton(
        onPressed: tool.onPressed,
        tooltip: tool.tooltip,
        iconSize: 22,
        color: Colors.white,
        constraints: const BoxConstraints(minWidth: slot, minHeight: slot),
        icon: tool.icon == null
            ? Text(
                tool.label!,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              )
            : Icon(tool.icon),
      ),
    );
  }
}

/// The one popup of the player: a side panel in landscape, a bottom sheet in
/// portrait. Both keep the picture visible behind a transparent dim, scroll
/// when the content is tall, and close from their own header or an outside tap.
class PlayerPanelHost extends StatelessWidget {
  const PlayerPanelHost({
    required this.title,
    required this.onClose,
    required this.children,
    super.key,
  });

  final String title;
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.sizeOf(context);
    if (size.width > size.height) {
      return PlayerSidePanel(
        title: title,
        onClose: onClose,
        children: children,
      );
    }
    final ThemeData theme = Theme.of(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * 0.82),
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xE6000000), Color(0xFF000000)],
            ),
            borderRadius: BorderRadiusDirectional.vertical(
              top: Radius.circular(AppRadii.extraLarge),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    margin: const EdgeInsets.only(top: AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      borderRadius: AppRadii.pillShape,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.xxs,
                    AppSpacing.xxs,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          onPressed: onClose,
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                          icon: const Icon(
                            PhosphorIconsRegular.x,
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.xl,
                    ),
                    children: children,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerPanelDivider extends StatelessWidget {
  const PlayerPanelDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: AppSpacing.md,
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}
