import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/downloads/data/download_providers.dart';

/// Opens the downloads page and shows how many episodes are in flight.
class DownloadsEntryButton extends ConsumerWidget {
  const DownloadsEntryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int count = ref.watch(activeDownloadCountProvider);

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        IconButton(
          onPressed: () => context.push('/downloads'),
          tooltip: l10n.downloadsTitle,
          icon: const Icon(AppIcons.downloadSimple, size: 21),
        ),
        if (count > 0)
          PositionedDirectional(
            top: 6,
            end: 5,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 15),
                height: 15,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: AppRadii.pillShape,
                ),
                child: Text(
                  '$count',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.mediaWhite,
                    fontSize: 9,
                    height: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
