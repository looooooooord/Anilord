import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

/// The hidden diagnostics panel: the version number opens it after seven taps.
Future<void> showDiagnosticsSheet(BuildContext context) {
  final AppLocalizations l10n = AppLocalizations.of(context);
  return AppSheets.show<void>(
    context,
    title: l10n.diagnosticsTitle,
    subtitle: l10n.diagnosticsHint,
    children: const <Widget>[_DiagnosticsActions()],
  );
}

class _DiagnosticsActions extends ConsumerWidget {
  const _DiagnosticsActions();

  static String _time(DateTime? at) =>
      at == null ? '-' : at.toIso8601String();

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // The inspector is part of the export, so a sync failure is never a
    // mystery when the log is read.
    await ref.read(syncServiceProvider).logInspector(_time);
    final String? path = await DiagnosticsLog.instance.filePath();
    if (path == null) {
      if (context.mounted) AppToast.error(context, l10n.diagnosticsExportFailed);
      return;
    }
    final File file = File(path);
    if (!await file.exists() || await file.length() == 0) {
      if (context.mounted) AppToast.show(context, l10n.diagnosticsEmpty);
      return;
    }
    await DiagnosticsLog.instance.flush();
    if (!context.mounted) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(path, mimeType: 'text/plain')],
          subject: l10n.diagnosticsTitle,
        ),
      );
    } on Object {
      if (context.mounted) AppToast.error(context, l10n.diagnosticsExportFailed);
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
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SyncService sync = ref.read(syncServiceProvider);
    final Map<String, SyncCollectionInfo> info = sync.inspectorSnapshot();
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
          child: Text(
            l10n.diagnosticsSyncTitle,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final MapEntry<String, SyncCollectionInfo> entry
            in info.entries)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.xxs,
              AppSpacing.lg,
              AppSpacing.xxs,
            ),
            child: Text(
              '${entry.key}: ${entry.value.listener} '
              'out=${entry.value.outboxSize} dead=${entry.value.deadLetters} '
              'err=${entry.value.lastError ?? '-'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        _row(
          context,
          icon: PhosphorIconsRegular.export,
          label: l10n.diagnosticsExport,
          onTap: () => _export(context, ref),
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
