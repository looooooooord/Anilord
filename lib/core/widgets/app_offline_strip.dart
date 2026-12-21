import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// A slim strip under the status bar shown only while the device is offline.
/// It takes its own safe-area padding so the page below can drop the top inset
/// and keep its normal height.
class AppOfflineStrip extends ConsumerWidget {
  const AppOfflineStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(offlineProvider)) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    return Material(
      color: semantic.warning.withValues(alpha: 0.14),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 30,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                AppIcons.wifiSlash,
                size: AppSizes.iconSmall,
                color: semantic.warning,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  AppLocalizations.of(context).offlineStrip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: semantic.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
