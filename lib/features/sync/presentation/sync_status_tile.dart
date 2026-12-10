import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_service.dart';

/// The account's sync line, shown in Settings: what it is doing, when it last
/// succeeded, how many changes wait, the last failure code, and one action
/// that retries the parked writes or runs a full reconcile.
class SyncStatusTile extends ConsumerWidget {
  const SyncStatusTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SyncService sync = ref.read(syncServiceProvider);
    final bool account = ref.watch(authControllerProvider).asData?.value != null;
    if (!account) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);

    return ValueListenableBuilder<SyncStatus>(
      valueListenable: sync.status,
      builder: (BuildContext context, SyncStatus status, Widget? _) {
        return ValueListenableBuilder<DateTime?>(
          valueListenable: sync.lastSyncedAt,
          builder: (BuildContext context, DateTime? at, Widget? _) {
            return ValueListenableBuilder<String?>(
              valueListenable: sync.lastError,
              builder: (BuildContext context, String? error, Widget? _) {
                final bool failed = status == SyncStatus.error;
                final String label = switch (status) {
                  SyncStatus.off => l10n.syncStatusOff,
                  SyncStatus.syncing => l10n.syncStatusSyncing,
                  SyncStatus.synced => at == null
                      ? l10n.syncStatusSynced
                      : l10n.syncStatusSyncedAt(
                          relativeReleaseTime(
                            context,
                            l10n,
                            at,
                            DateTime.now(),
                            numbers,
                          ),
                        ),
                  SyncStatus.offline => l10n.syncStatusOffline,
                  SyncStatus.error => l10n.syncStatusError,
                };
                final bool pending = sync.hasPendingWrites;
                final int pendingCount = sync.pendingWriteCount;
                // One short line under the state: the failure code when there
                // is one, otherwise the queue size, otherwise the last
                // success. The document path stays in the diagnostics export.
                final String detail = failed
                    ? l10n.syncLastError(_errorCode(error))
                    : pending
                    ? l10n.syncPendingChanges(numbers.count(pendingCount))
                    : at == null
                    ? l10n.syncNeverSynced
                    : l10n.syncStatusSyncedAt(
                        relativeReleaseTime(
                          context,
                          l10n,
                          at,
                          DateTime.now(),
                          numbers,
                        ),
                      );
                return Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.xs,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        failed
                            ? PhosphorIconsRegular.warningCircle
                            : PhosphorIconsRegular.arrowsClockwise,
                        size: 19,
                        color: failed ? scheme.error : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: failed ? scheme.error : scheme.onSurface,
                              ),
                            ),
                            Text(
                              detail,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => pending || failed
                            ? sync.retryDeadLetters()
                            : sync.reconcile(),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          foregroundColor: scheme.primary,
                          textStyle: theme.textTheme.labelLarge,
                        ),
                        child: Text(
                          failed || pending ? l10n.syncRetry : l10n.syncNow,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  /// The Firestore code alone: a row is too narrow for the document path.
  static String _errorCode(String? error) {
    if (error == null || error.isEmpty) return 'unknown';
    return error.split(' ').first;
  }
}
