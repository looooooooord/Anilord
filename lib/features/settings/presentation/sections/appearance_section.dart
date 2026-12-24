import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/theme/accent_controller.dart';
import 'package:anilord/core/theme/accent_theme.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/voice/voice_language_sheet.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_sheets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final Locale locale = ref.watch(localeControllerProvider);
    final AppThemeMode themeMode = ref.watch(themeControllerProvider);
    final AccentTheme accent = ref.watch(accentThemeProvider);
    final bool amoled = ref.watch(amoledModeProvider);
    final AppSettings settings = ref.watch(appSettingsProvider);
    final String? voiceLocaleId = ref.watch(voiceLocalePreferenceProvider);
    final List<VoiceLocale> voiceLocales =
        ref.watch(voiceLocalesProvider).asData?.value ?? const <VoiceLocale>[];
    String voiceLabel = l10n.voiceLanguageApp;
    for (final VoiceLocale locale in voiceLocales) {
      if (locale.id == voiceLocaleId) voiceLabel = locale.name;
    }

    final bool isDark = theme.brightness == Brightness.dark;

    final String themeLabel = switch (themeMode) {
      AppThemeMode.system => l10n.themeSystem,
      AppThemeMode.light => l10n.themeLight,
      AppThemeMode.dark => l10n.themeDark,
    };
    final String sizeLabel = switch (settings.textScale) {
      AppTextScale.small => l10n.fontSizeSmall,
      AppTextScale.normal => l10n.fontSizeDefault,
      AppTextScale.large => l10n.fontSizeLarge,
    };
    final String layoutLabel = settings.cardLayout == AnimeCardLayout.grid
        ? l10n.cardLayoutGrid
        : l10n.cardLayoutList;
    final String digitsLabel = settings.digits == AppDigits.arabicIndic
        ? l10n.digitsArabic
        : l10n.digitsWestern;
    final String densityLabel = settings.density == ListDensity.compact
        ? l10n.densityCompact
        : l10n.densityComfortable;
    return SettingsSection(
      title: l10n.settingsSectionAppearance,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.translate,
          title: l10n.settingsLanguage,
          value: locale.languageCode == 'en'
              ? l10n.languageEnglish
              : l10n.languageArabic,
          onTap: () async {
            final String? code = await showSettingsChoiceSheet<String>(
              context,
              title: l10n.settingsLanguage,
              selected: locale.languageCode,
              options: <ChoiceOption<String>>[
                ChoiceOption<String>(value: 'ar', label: l10n.languageArabic),
                ChoiceOption<String>(value: 'en', label: l10n.languageEnglish),
              ],
            );
            if (code == null || !context.mounted) return;
            // Language changes apply straight away; MaterialApp rebuilds the
            // text in place. No snapshot or overlay is placed over the screen.
            await ref
                .read(localeControllerProvider.notifier)
                .select(Locale(code));
          },
        ),
        SettingsRow(
          icon: AppIcons.microphone,
          title: l10n.voiceLanguageTitle,
          value: voiceLabel,
          onTap: () => showVoiceLanguageSheet(context),
        ),
        SettingsRow(
          icon: AppIcons.moon,
          title: l10n.settingsTheme,
          value: themeLabel,
          onTap: () async {
            final AppThemeMode? mode =
                await showSettingsChoiceSheet<AppThemeMode>(
                  context,
                  title: l10n.settingsTheme,
                  selected: themeMode,
                  options: <ChoiceOption<AppThemeMode>>[
                    ChoiceOption<AppThemeMode>(
                      value: AppThemeMode.system,
                      label: l10n.themeSystem,
                    ),
                    ChoiceOption<AppThemeMode>(
                      value: AppThemeMode.light,
                      label: l10n.themeLight,
                    ),
                    ChoiceOption<AppThemeMode>(
                      value: AppThemeMode.dark,
                      label: l10n.themeDark,
                    ),
                  ],
                );
            if (mode == null || !context.mounted) return;
            // The new appearance opens as a circle over the old canvas
            // (ThemeReveal). Nothing is captured or left over the page.
            await ref.read(themeControllerProvider.notifier).select(mode);
          },
        ),
        SettingsSwitchRow(
          icon: AppIcons.sparkle,
          title: l10n.settingsAmoled,
          subtitle: l10n.settingsAmoledHint,
          value: amoled,
          enabled: isDark,
          onChanged: (bool value) =>
              ref.read(amoledModeProvider.notifier).setEnabled(value),
        ),
        SettingsRow(
          icon: AppIcons.paintBrush,
          title: 'لون التطبيق',
          value: accent.id,
          onTap: () async {
            await showModalBottomSheet<void>(
              context: context,
              builder: (BuildContext ctx) => _AccentSheet(
                selected: accent,
                onSelect: (AccentTheme t) async {
                  await ref.read(accentThemeProvider.notifier).select(t);
                  if (context.mounted) Navigator.of(ctx).pop();
                },
              ),
            );
          },
        ),
        SettingsRow(
          icon: AppIcons.textT,
          title: l10n.settingsFontSize,
          value: sizeLabel,
          onTap: () async {
            final AppTextScale? scale =
                await showSettingsChoiceSheet<AppTextScale>(
                  context,
                  title: l10n.settingsFontSize,
                  selected: settings.textScale,
                  options: <ChoiceOption<AppTextScale>>[
                    ChoiceOption<AppTextScale>(
                      value: AppTextScale.small,
                      label: l10n.fontSizeSmall,
                    ),
                    ChoiceOption<AppTextScale>(
                      value: AppTextScale.normal,
                      label: l10n.fontSizeDefault,
                    ),
                    ChoiceOption<AppTextScale>(
                      value: AppTextScale.large,
                      label: l10n.fontSizeLarge,
                    ),
                  ],
                );
            if (scale == null) return;
            await ref.read(appSettingsProvider.notifier).setTextScale(scale);
          },
        ),
        SettingsRow(
          icon: AppIcons.hash,
          title: l10n.settingsDigits,
          value: digitsLabel,
          onTap: () async {
            final AppDigits? digits = await showSettingsChoiceSheet<AppDigits>(
              context,
              title: l10n.settingsDigits,
              selected: settings.digits,
              options: <ChoiceOption<AppDigits>>[
                ChoiceOption<AppDigits>(
                  value: AppDigits.western,
                  label: l10n.digitsWestern,
                ),
                ChoiceOption<AppDigits>(
                  value: AppDigits.arabicIndic,
                  label: l10n.digitsArabic,
                ),
              ],
            );
            if (digits == null) return;
            await ref.read(appSettingsProvider.notifier).setDigits(digits);
          },
        ),
        SettingsRow(
          icon: AppIcons.rows,
          title: l10n.settingsDensity,
          value: densityLabel,
          onTap: () async {
            final ListDensity? density =
                await showSettingsChoiceSheet<ListDensity>(
                  context,
                  title: l10n.settingsDensity,
                  selected: settings.density,
                  options: <ChoiceOption<ListDensity>>[
                    ChoiceOption<ListDensity>(
                      value: ListDensity.comfortable,
                      label: l10n.densityComfortable,
                    ),
                    ChoiceOption<ListDensity>(
                      value: ListDensity.compact,
                      label: l10n.densityCompact,
                    ),
                  ],
                );
            if (density == null) return;
            await ref.read(appSettingsProvider.notifier).setDensity(density);
          },
        ),
        SettingsRow(
          icon: AppIcons.squaresFour,
          title: l10n.settingsCardLayout,
          value: layoutLabel,
          onTap: () async {
            final AnimeCardLayout? layout =
                await showSettingsChoiceSheet<AnimeCardLayout>(
                  context,
                  title: l10n.settingsCardLayout,
                  selected: settings.cardLayout,
                  options: <ChoiceOption<AnimeCardLayout>>[
                    ChoiceOption<AnimeCardLayout>(
                      value: AnimeCardLayout.list,
                      label: l10n.cardLayoutList,
                    ),
                    ChoiceOption<AnimeCardLayout>(
                      value: AnimeCardLayout.grid,
                      label: l10n.cardLayoutGrid,
                    ),
                  ],
                );
            if (layout == null) return;
            await ref.read(appSettingsProvider.notifier).setCardLayout(layout);
          },
        ),
      ],
    );
  }
}

class _AccentSheet extends StatelessWidget {
  const _AccentSheet({required this.selected, required this.onSelect});

  final AccentTheme selected;
  final ValueChanged<AccentTheme> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: <Widget>[
          for (final AccentTheme t in AccentCatalog.themes)
            GestureDetector(
              onTap: () => onSelect(t),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppAccentColors.fromSeed(t.seed, Theme.of(context).brightness).accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: t.id == selected.id
                        ? Theme.of(context).colorScheme.onSurface
                        : AppColors.transparent,
                    width: 3,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
