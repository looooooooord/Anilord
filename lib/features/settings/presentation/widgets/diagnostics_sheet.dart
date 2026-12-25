import 'dart:async';
import 'dart:io';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/data_saver.dart';
import 'package:anilord/core/sources/models/episode.dart';
import 'package:anilord/core/sources/models/latest_episode.dart';
import 'package:anilord/core/sources/models/paged_result.dart';
import 'package:anilord/core/sources/providers.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/downloads/data/download_diagnostics.dart';
import 'package:anilord/features/downloads/data/download_options_hub.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';
import 'package:anilord/features/downloads/domain/download_preferences.dart';
import 'package:anilord/features/notifications/presentation/notifications_diagnostics_screen.dart';
import 'package:anilord/features/settings/presentation/widgets/source_health_screen.dart';
import 'package:anilord/features/settings/presentation/widgets/sync_diagnostics_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class _DiagnosticsActions extends ConsumerStatefulWidget {
  const _DiagnosticsActions();

  @override
  ConsumerState<_DiagnosticsActions> createState() => _DiagnosticsActionsState();
}

class _DiagnosticsActionsState extends ConsumerState<_DiagnosticsActions> {
  String? _testReport;
  bool _running = false;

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

  String _downloadReport() {
    final DownloadPreferences prefs = ref.read(downloadPreferencesProvider);
    final DataSaverMode saver = ref.read(dataSaverProvider).mode;
    final StringBuffer buffer = StringBuffer()
      ..writeln('== settings ==')
      ..writeln(
        describeDownloadPreferences(
          quality: prefs.quality.resolution,
          fallback: prefs.fallbackQuality.resolution,
          wifiOnly: prefs.wifiOnly,
          dataSaver: saver != DataSaverMode.off,
          concurrent: prefs.concurrentDownloads,
          maxSpeedMbps: prefs.maxSpeedMbps,
          storage: prefs.storageLocation.name,
          deleteAfterWatch: prefs.deleteAfterWatch,
          showInGallery: prefs.showInGallery,
          notifications: prefs.notifications,
          autoResume: prefs.autoResume,
        ),
      )
      ..writeln(
        'fallback: asked=${prefs.quality.resolution} '
        'fallback=${prefs.fallbackQuality.resolution}',
      );
    if (_testReport != null) {
      buffer
        ..writeln('== options test ==')
        ..write(_testReport);
    }
    final List<DownloadDiagnosticEntry> entries =
        DownloadDiagnostics.instance.entries;
    buffer.writeln('== last start errors (${entries.length}) ==');
    if (entries.isEmpty) {
      buffer.writeln('none');
    } else {
      for (final DownloadDiagnosticEntry entry in entries) {
        buffer.writeln(entry.line());
      }
    }
    return buffer.toString();
  }

  Future<void> _copyReport() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: _downloadReport()));
    if (!mounted) return;
    AppToast.show(context, l10n.diagnosticsTestCopied);
  }

  /// Runs the same resolution the options popup uses on the latest episode
  /// and prints every stage with its timing, certainty flags and origin.
  Future<void> _testOptions() async {
    if (_running) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _running = true;
      _testReport = l10n.diagnosticsTestRunning;
    });
    final StringBuffer buffer = StringBuffer();
    final Stopwatch clock = Stopwatch()..start();
    final DownloadPreferences prefs = ref.read(downloadPreferencesProvider);
    try {
      final PagedResult<LatestEpisode> feed = await ref.read(
        latestFeedProvider.future,
      );
      final LatestEpisode? latest = feed.items.isEmpty
          ? null
          : feed.items.first;
      if (latest == null) {
        buffer.writeln(l10n.diagnosticsTestNoEpisode);
      } else {
        final Episode episode = await ref
            .read(downloadCoordinatorProvider)
            .prepareOptions(
              episodeRef: latest.episodeRef,
              animeRef: latest.animeRef,
              episodeNumber: latest.episodeNumber,
            );
        // A neutral handle only: never the reference, a title or a URL.
        buffer.writeln(
          'episode=${episode.ref.opaque.hashCode.toRadixString(16)} '
          'number=${episode.number}',
        );
        final DownloadOptionsHub hub = ref.read(downloadOptionsHubProvider);
        final Completer<void> done = Completer<void>();
        void finish() {
          if (!done.isCompleted) done.complete();
        }

        hub.watch(episode, (DownloadOptionsSnapshot snapshot) {
          if (!mounted) return;
          final int elapsed = clock.elapsedMilliseconds;
          final String text = describeOptionsSnapshot(snapshot, elapsed);
          final bool quietCache =
              snapshot.fromCache &&
              snapshot.stage == DownloadOptionsStage.complete &&
              snapshot.refreshing;
          if (quietCache) {
            buffer.writeln('cache ${snapshot.estimate.heights.join(',')} 0ms');
          } else {
            buffer.write(text);
          }
          final int selected = prefs.quality.height;
          final int fallback = prefs.fallbackQuality.height;
          final List<int> heights = snapshot.estimate.heights;
          if (heights.isNotEmpty) {
            final bool hasSelected = heights.contains(selected);
            final bool hasFallback = heights.contains(fallback);
            buffer.writeln(
              '  fallback decision: selected=$selected '
              'present=$hasSelected fallback=$fallback '
              'present=$hasFallback '
              'decision=${hasSelected ? 'selected' : hasFallback ? 'fallback' : 'nearest'}',
            );
          }
          if (snapshot.stage == DownloadOptionsStage.complete &&
              !snapshot.refreshing) {
            finish();
          } else if (snapshot.stage == DownloadOptionsStage.failed) {
            buffer.writeln('failing step: error=${snapshot.error?.name}');
            finish();
          }
          if (mounted) setState(() => _testReport = buffer.toString());
        });
        await done.future.timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            hub.cancelEpisode(episode);
            buffer.writeln('failing step: timeout 30000ms');
          },
        );
      }
    } on Object catch (error) {
      buffer.writeln('failing step: ${error.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _testReport = buffer.toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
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
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xxs,
          ),
          child: Text(
            l10n.diagnosticsDownloads,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: Text(
            l10n.diagnosticsDownloadsHint,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        _row(
          context,
          icon: AppIcons.listChecks,
          label: _running
              ? l10n.diagnosticsTestRunning
              : l10n.diagnosticsTestOptions,
          onTap: _running ? null : () => unawaited(_testOptions()),
        ),
        _row(
          context,
          icon: AppIcons.export,
          label: l10n.diagnosticsTestCopy,
          onTap: () => unawaited(_copyReport()),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadii.small),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                _testReport ?? l10n.diagnosticsTestEmpty,
                textDirection: TextDirection.ltr,
                style: theme.textTheme.labelSmall?.copyWith(height: 1.4),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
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
