import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/player/domain/player_preferences.dart';

class ChoiceOption<T> {
  const ChoiceOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// A rounded bottom sheet with a radio-style list; the choice applies the
/// moment it is tapped.
Future<T?> showSettingsChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<ChoiceOption<T>> options,
  required T selected,
}) {
  return AppSheets.show<T>(
    context,
    title: title,
    showHeader: false,
    body: _ChoiceSheet<T>(title: title, options: options, selected: selected),
  );
}

class _ChoiceSheet<T> extends StatelessWidget {
  const _ChoiceSheet({
    required this.title,
    required this.options,
    required this.selected,
  });

  final String title;
  final List<ChoiceOption<T>> options;
  final T selected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetHandle(),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
              itemCount: options.length,
              itemBuilder: (BuildContext context, int index) {
                final ChoiceOption<T> option = options[index];
                final bool isSelected = option.value == selected;
                return InkWell(
                  onTap: () => Navigator.of(context).pop(option.value),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.lg,
                      AppSpacing.sm + AppSpacing.xxs,
                      AppSpacing.lg,
                      AppSpacing.sm + AppSpacing.xxs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.label,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: isSelected
                                  ? scheme.primary
                                  : scheme.onSurface,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(
                            AppIcons.checkCircleFill,
                            size: 20,
                            color: scheme.primary,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsetsDirectional.only(top: AppSpacing.sm),
        width: 32,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurfaceVariant
              .withValues(alpha: 0.3),
          borderRadius: AppRadii.pillShape,
        ),
      ),
    );
  }
}

/// The subtitle controls, with a live preview strip above them.
Future<void> showSubtitleSettingsSheet(BuildContext context) {
  return AppSheets.show<void>(
    context,
    title: AppLocalizations.of(context).subtitlesTitle,
    showHeader: false,
    scrollable: false,
    body: const _SubtitleSheet(),
  );
}

class _SubtitleSheet extends ConsumerWidget {
  const _SubtitleSheet();

  static const List<Color> _colors = <Color>[
    AppColors.mediaWhite,
    AppColors.subtitleYellow,
    AppColors.subtitleCyan,
    AppColors.subtitleGreen,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PlayerPreferences prefs = ref.watch(playerPreferencesProvider);
    final PlayerPreferencesController controller = ref.read(
      playerPreferencesProvider.notifier,
    );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            Padding(
              padding: const EdgeInsetsDirectional.only(
                top: AppSpacing.xs,
                bottom: AppSpacing.md,
              ),
              child: Text(
                l10n.settingsSubtitles,
                style: theme.textTheme.titleMedium,
              ),
            ),
            // The preview: the sample line over a dark still-like surface.
            Container(
              height: 132,
              alignment: Alignment.bottomCenter,
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                borderRadius: AppRadii.largeShape,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    AppColors.previewTop,
                    AppColors.previewBottom,
                  ],
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.mediaScrim.withValues(
                    alpha: prefs.subtitleBackdropAlpha,
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.small),
                ),
                child: Text(
                  l10n.subtitlePreview,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Color(prefs.subtitleColor),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.subtitleSize,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (int size = 0; size < 3; size++)
                  _PillChoice(
                    label: switch (size) {
                      0 => l10n.subtitleSizeSmall,
                      2 => l10n.subtitleSizeLarge,
                      _ => l10n.subtitleSizeMedium,
                    },
                    selected: prefs.subtitleSize == size,
                    onTap: () =>
                        controller.update(prefs.copyWith(subtitleSize: size)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.subtitleColor,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: <Widget>[
                for (final Color color in _colors)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: AppSpacing.sm,
                    ),
                    child: InkWell(
                      onTap: () => controller.update(
                        prefs.copyWith(subtitleColor: color.toARGB32()),
                      ),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                          border: Border.all(
                            color: prefs.subtitleColor == color.toARGB32()
                                ? scheme.primary
                                : scheme.outlineVariant,
                            width: prefs.subtitleColor == color.toARGB32()
                                ? 2.5
                                : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.subtitleBackgroundLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (int style = 0; style < 3; style++)
                  _PillChoice(
                    label: switch (style) {
                      0 => l10n.subtitleBackgroundNone,
                      2 => l10n.subtitleBackgroundSolid,
                      _ => l10n.subtitleBackgroundSoft,
                    },
                    selected: prefs.subtitleBackground == style,
                    onTap: () => controller.update(
                      prefs.copyWith(subtitleBackground: style),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PillChoice extends StatelessWidget {
  const _PillChoice({
    required this.label,
    required this.selected,
    required this.onTap,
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
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.14)
              : scheme.surfaceContainerHighest,
          borderRadius: AppRadii.pillShape,
          border: Border.all(
            color: selected ? scheme.primary : AppColors.transparent,
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
