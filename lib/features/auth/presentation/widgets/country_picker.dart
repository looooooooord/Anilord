import 'package:anilord/core/constants/countries.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// Shows the country list in a floating sheet and returns the chosen
/// country, or null when nothing was chosen.
Future<AppCountry?> pickCountry(
  BuildContext context, {
  required String? current,
}) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return AppSheets.raw<AppCountry>(
    context,
    builder: (BuildContext context) => _CountrySheet(
      current: current,
      title: l10n.countryPickerTitle,
      searchHint: l10n.searchCountry,
    ),
  );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({
    required this.current,
    required this.title,
    required this.searchHint,
  });

  final String? current;
  final String title;
  final String searchHint;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String language = Localizations.localeOf(context).languageCode;
    final bool arabic = language == 'ar';
    final String query = _query.trim().toLowerCase();
    final List<AppCountry> visible = <AppCountry>[
      for (final AppCountry country in kAppCountries)
        if (query.isEmpty ||
            country.arabic.toLowerCase().contains(query) ||
            country.english.toLowerCase().contains(query))
          country,
    ];

    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.62,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 32,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                        borderRadius: AppRadii.pillShape,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(widget.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _search,
                    onChanged: (String value) => setState(() => _query = value),
                    textInputAction: TextInputAction.search,
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      hintText: widget.searchHint,
                      hintStyle: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      prefixIcon: Icon(
                        PhosphorIconsRegular.magnifyingGlass,
                        size: 19,
                        color: scheme.onSurfaceVariant,
                      ),
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest.withValues(
                        alpha: theme.brightness == Brightness.dark ? 0.5 : 0.55,
                      ),
                      border: const OutlineInputBorder(
                        borderRadius: AppRadii.largeShape,
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsetsDirectional.only(
                  bottom: AppSpacing.xl,
                ),
                itemCount: visible.length,
                itemBuilder: (BuildContext context, int index) {
                  final AppCountry country = visible[index];
                  final bool selected = country.code == widget.current;
                  return ListTile(
                    onTap: () => Navigator.of(context).pop(country),
                    title: Text(
                      '${country.flag}  ${country.name(arabic)}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: selected ? scheme.primary : scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    trailing: selected
                        ? Icon(
                            PhosphorIconsRegular.check,
                            size: 18,
                            color: scheme.primary,
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
