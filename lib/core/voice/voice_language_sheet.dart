import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the voice search language list as a normal sheet.
///
/// It lives in Settings, directly under the app language, and it is the same
/// device-level choice the voice sheet offers.
Future<void> showVoiceLanguageSheet(BuildContext context) {
  return AppSheets.show<void>(
    context,
    title: AppLocalizations.of(context).voiceLanguageTitle,
    scrollable: false,
    body: const VoiceLanguagePicker(),
  );
}

/// «لغة التطبيق» first, then every installed recognition locale, searchable.
class VoiceLanguagePicker extends ConsumerStatefulWidget {
  const VoiceLanguagePicker({super.key});

  @override
  ConsumerState<VoiceLanguagePicker> createState() =>
      _VoiceLanguagePickerState();
}

class _VoiceLanguagePickerState extends ConsumerState<VoiceLanguagePicker> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String? preferred = ref.watch(voiceLocalePreferenceProvider);
    final AsyncValue<List<VoiceLocale>> locales = ref.watch(
      voiceLocalesProvider,
    );

    final String needle = _query.trim().toLowerCase();
    final List<VoiceLocale> items = <VoiceLocale>[
      for (final VoiceLocale locale in locales.asData?.value ?? <VoiceLocale>[])
        if (needle.isEmpty ||
            locale.name.toLowerCase().contains(needle) ||
            locale.id.toLowerCase().contains(needle))
          locale,
    ];

    void select(String? id) {
      unawaited(ref.read(voiceLocalePreferenceProvider.notifier).select(id));
      Navigator.of(context).pop();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: TextField(
            controller: _search,
            onChanged: (String value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.voiceLanguageSearch,
              prefixIcon: Icon(
                AppIcons.magnifyingGlass,
                size: AppSizes.iconMedium,
                color: scheme.onSurfaceVariant,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: <Widget>[
              if (needle.isEmpty)
                _row(
                  context,
                  label: l10n.voiceLanguageApp,
                  selected: preferred == null,
                  onTap: () => select(null),
                ),
              for (final VoiceLocale locale in items)
                _row(
                  context,
                  label: locale.name,
                  selected: preferred == locale.id,
                  onTap: () => select(locale.id),
                ),
              if (items.isEmpty && needle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(
                    l10n.voiceLanguageEmpty,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.listItemHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: selected ? scheme.primary : scheme.onSurface,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (selected)
                Icon(
                  AppIcons.check,
                  size: AppSizes.iconMedium,
                  color: scheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
