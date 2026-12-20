import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class ReauthPasswordSheet extends StatefulWidget {
  const ReauthPasswordSheet({required this.l10n, super.key});

  final AppLocalizations l10n;

  @override
  State<ReauthPasswordSheet> createState() => _ReauthPasswordSheetState();
}

class _ReauthPasswordSheetState extends State<ReauthPasswordSheet> {
  final TextEditingController _ctrl = TextEditingController();
  final bool _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = widget.l10n;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.currentPasswordLabel,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _ctrl,
              obscureText: _obscure,
              autofocus: true,
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.5 : 0.55,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadii.largeShape,
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_ctrl.text),
              child: Text(l10n.saveChanges),
            ),
          ],
        ),
      ),
    );
  }
}
