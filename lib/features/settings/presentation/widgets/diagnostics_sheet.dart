import 'dart:async';
import 'dart:io';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/notifications/presentation/notifications_diagnostics_screen.dart';
import 'package:anilord/features/settings/presentation/widgets/source_health_screen.dart';
import 'package:anilord/features/settings/presentation/widgets/sync_diagnostics_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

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

class _DiagnosticsActions extends StatelessWidget {
  const _DiagnosticsActions();

  Future<void> _export(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? path = await DiagnosticsLog.instance.filePath();
    if (path == null) {
      if (context.mounted) {
        AppToast.error(context, l10n.diagnosticsExportFailed);
      }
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
      if (context.mounted) {
        AppToast.error(context, l10n.diagnosticsExportFailed);
      }
    }
  }

  Future<void> _clear(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await DiagnosticsLog.instance.clear();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    AppToast.afterDismiss(l10n.diagnosticsCleared, kind: AppToastKind.success);
  }

  void _openSync(BuildContext context) {
    unawaited(
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const SyncDiagnosticsScreen(),
        ),
      ),
    );
  }

  void _openSourceHealth(BuildContext context) {
    unawaited(
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const SourceHealthScreen(),
        ),
      ),
    );
  }

  void _openNotifications(BuildContext context) {
    unawaited(
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              const NotificationsDiagnosticsScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _row(
          context,
          icon: AppIcons.arrowsClockwise,
          label: l10n.syncLabel,
          onTap: () => _openSync(context),
        ),
        _row(
          context,
          icon: AppIcons.bell,
          label: l10n.notificationsTitle,
          onTap: () => _openNotifications(context),
        ),
        _row(
          context,
          icon: AppIcons.shieldChevron,
          label: l10n.sourceHealthTitle,
          onTap: () => _openSourceHealth(context),
        ),
        _row(
          context,
          icon: AppIcons.export,
          label: l10n.diagnosticsExport,
          onTap: () => _export(context),
        ),
        _row(
          context,
          icon: AppIcons.trash,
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
