import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/explore/data/recent_searches.dart';
import 'package:anilord/features/library/data/continue_watching.dart';
import 'package:anilord/features/privacy/domain/incognito.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

/// The «الخصوصية» group: the incognito switch and the two histories it can
/// clear, each with a five-second undo.
class PrivacySection extends ConsumerWidget {
  const PrivacySection({super.key});

  /// The banner is announced once per launch, not on every rebuild.
  static bool _announced = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool incognito = ref.watch(incognitoProvider);

    return SettingsSection(
      title: l10n.privacyTitle,
      children: <Widget>[
        SettingsSwitchRow(
          icon: PhosphorIconsRegular.eyeSlash,
          title: l10n.incognitoMode,
          subtitle: l10n.incognitoBody,
          value: incognito,
          onChanged: (bool value) async {
            await ref.read(incognitoProvider.notifier).set(value);
            if (!context.mounted) return;
            if (value && !_announced) {
              _announced = true;
              AppToast.show(context, l10n.incognitoOn);
            }
          },
        ),
        SettingsDivider(),
        SettingsRow(
          icon: PhosphorIconsRegular.magnifyingGlass,
          title: l10n.clearRecentSearches,
          onTap: () => _clearSearches(context, ref, l10n),
        ),
        SettingsDivider(),
        SettingsRow(
          icon: PhosphorIconsRegular.playCircle,
          title: l10n.clearContinueWatching,
          onTap: () => _clearContinueWatching(context, ref, l10n),
        ),
      ],
    );
  }

  Future<void> _clearSearches(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final RecentSearchesController controller = ref.read(
      recentSearchesProvider.notifier,
    );
    final List<String> before = controller.snapshot;
    if (before.isEmpty) return;
    if (!await _confirm(context, l10n)) return;
    await controller.clear();
    if (!context.mounted) return;
    AppToast.show(
      context,
      l10n.privacyCleared,
      actionLabel: l10n.undo,
      onAction: () => unawaited(controller.restore(before)),
    );
  }

  Future<void> _clearContinueWatching(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final ContinueWatchingController controller = ref.read(
      continueWatchingProvider.notifier,
    );
    if (!await _confirm(context, l10n)) return;
    final List<AnimeRef> cleared = await controller.clearAll();
    if (!context.mounted) return;
    AppToast.show(
      context,
      l10n.privacyCleared,
      actionLabel: l10n.undo,
      onAction: () => unawaited(controller.restoreAll(cleared)),
    );
  }

  Future<bool> _confirm(BuildContext context, AppLocalizations l10n) async {
    final bool? yes = await AppSheets.dialog<bool>(
      context,
      title: l10n.privacyClearTitle,
      message: l10n.privacyClearBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.clearAction,
      primaryValue: true,
      destructive: true,
    );
    return yes ?? false;
  }
}

/// The small mask that says incognito is on; a tap turns it off.
class IncognitoIndicator extends ConsumerWidget {
  const IncognitoIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(incognitoProvider)) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    return IconButton(
      tooltip: l10n.incognitoOff,
      iconSize: 19,
      color: theme.colorScheme.onSurfaceVariant,
      icon: const Icon(PhosphorIconsRegular.eyeSlash),
      onPressed: () => ref.read(incognitoProvider.notifier).set(false),
    );
  }
}
