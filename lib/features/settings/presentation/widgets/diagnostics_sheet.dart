import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';

/// The hidden diagnostics panel. Nothing links to it: seven taps on the
/// version in «حول التطبيق» open it.
Future<void> showDiagnosticsSheet(BuildContext context) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return AppSheets.show<void>(
    context,
    title: l10n.diagnosticsTitle,
    children: const <Widget>[_DiagnosticsActions()],
  );
}

class _DiagnosticsActions extends ConsumerStatefulWidget {
  const _DiagnosticsActions();

  @override
  ConsumerState<_DiagnosticsActions> createState() => _DiagnosticsActionsState();
}

class _DiagnosticsActionsState extends ConsumerState<_DiagnosticsActions> {
  Future<void> _copy(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DiagnosticsLog log = DiagnosticsLog.instance;
    if (!await log.hasEntries()) {
      if (context.mounted) AppToast.show(context, l10n.diagnosticsEmpty);
      return;
    }
    await log.flush();
    await Clipboard.setData(ClipboardData(text: log.read()));
    if (context.mounted) AppToast.success(context, l10n.diagnosticsCopied);
  }

  Future<void> _share(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DiagnosticsLog log = DiagnosticsLog.instance;
    final String? path = await log.filePath();
    if (path == null || !await log.hasEntries()) {
      if (context.mounted) {
        AppToast.error(context, l10n.diagnosticsExportFailed);
      }
      return;
    }
    await log.flush();
    if (!context.mounted) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(path, mimeType: 'text/plain')],
          subject: l10n.diagnosticsTitle,
        ),
      );
    } on Object {
      if (context.mounted) {
        AppToast.error(context, l10n.diagnosticsExportFailed);
      }
    }
  }

  Future<void> _clear(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await DiagnosticsLog.instance.clear();
    if (!context.mounted) return;
    AppToast.success(context, l10n.diagnosticsCleared);
    Navigator.of(context, rootNavigator: true).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String text = DiagnosticsLog.instance.read();
    final List<String> lines = text.isEmpty
        ? const <String>[]
        : text.split('\n');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(
              l10n.diagnosticsEmpty,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else
          Container(
            margin: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            padding: const EdgeInsetsDirectional.all(AppSpacing.sm),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: AppRadii.mediumShape,
            ),
            child: SingleChildScrollView(
              reverse: true,
              child: SelectableText(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: 'monospace',
                  height: 1.4,
                ),
              ),
            ),
          ),
        _row(
          context,
          icon: PhosphorIconsRegular.copy,
          label: l10n.diagnosticsCopy,
          onTap: () => _copy(context),
        ),
        _row(
          context,
          icon: PhosphorIconsRegular.export,
          label: l10n.diagnosticsShare,
          onTap: () => _share(context),
        ),
        _row(
          context,
          icon: PhosphorIconsRegular.trash,
          label: l10n.diagnosticsClear,
          onTap: () => _clear(context),
          destructive: true,
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              icon,
              size: 19,
              color: destructive ? scheme.error : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: destructive ? scheme.error : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
