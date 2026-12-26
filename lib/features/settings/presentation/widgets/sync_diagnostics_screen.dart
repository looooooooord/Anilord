import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Hidden «المزامنة» report: per-collection reads/writes since start and
/// today, cursor ages, outbox size, attached listeners, last full-read reason
/// and safety-valve triggers. It contains no account id, title or source name.
class SyncDiagnosticsScreen extends ConsumerStatefulWidget {
  const SyncDiagnosticsScreen({super.key});

  @override
  ConsumerState<SyncDiagnosticsScreen> createState() =>
      _SyncDiagnosticsScreenState();
}

class _SyncDiagnosticsScreenState extends ConsumerState<SyncDiagnosticsScreen> {
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  String _age(Duration? age) {
    if (age == null) return '—';
    if (age.inDays > 0) return '${age.inDays}d';
    if (age.inHours > 0) return '${age.inHours}h';
    if (age.inMinutes > 0) return '${age.inMinutes}m';
    return '${age.inSeconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SyncDiagnostics data = ref.read(syncServiceProvider).diagnostics();

    Widget section(String title) => Padding(
      padding: const EdgeInsetsDirectional.only(
        top: AppSpacing.md,
        bottom: AppSpacing.xs,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    Widget line(String label, String value, {bool bad = false}) => Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: bad ? scheme.error : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );

    final String listeners = data.attachedListeners.isEmpty
        ? l10n.syncDiagnosticsNone
        : data.attachedListeners.join(', ');

    return Scaffold(
      appBar: AppBar(title: Text(l10n.syncDiagnosticsTitle)),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        children: <Widget>[
          section(l10n.syncDiagnosticsSummary),
          line(l10n.syncDiagnosticsDay, data.dayKey),
          line(l10n.syncDiagnosticsReads, '${data.readsToday}'),
          line(l10n.syncDiagnosticsWrites, '${data.writesToday}'),
          line(
            l10n.syncDiagnosticsState,
            data.throttled
                ? l10n.syncStatusThrottled
                : l10n.syncStatusSynced,
            bad: data.throttled,
          ),
          line(l10n.syncDiagnosticsOutbox, '${data.outboxSize}'),
          line(l10n.syncDiagnosticsListeners, listeners),
          line(
            l10n.syncDiagnosticsLastFullRead,
            data.lastFullReadReason ?? l10n.syncDiagnosticsNone,
          ),
          line(
            l10n.syncDiagnosticsSafetyValve,
            '${data.safetyValveTriggers}',
            bad: data.safetyValveTriggers > 0,
          ),
          section(l10n.syncDiagnosticsCollections),
          for (final SyncCollectionDiagnostics collection in data.collections)
            line(
              collection.name,
              '${collection.readsSinceStart} / ${collection.writesSinceStart}'
              ' — ${collection.readsToday} / ${collection.writesToday}',
            ),
          section(l10n.syncDiagnosticsCursors),
          for (final SyncCursorDiagnostics cursor in data.cursors)
            line(
              cursor.collection,
              cursor.at == null
                  ? l10n.syncDiagnosticsNone
                  : '${cursor.at!.toIso8601String()} (${_age(cursor.age)})',
            ),
        ],
      ),
    );
  }
}
