import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_network_image.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

/// One action in a card sheet.
///
/// The sheet closes before the action runs, so an action may open another
/// sheet or a dialog without stacking on a route that is leaving.
@immutable
class CardAction {
  const CardAction({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.destructive = false,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final FutureOr<void> Function() onSelected;

  /// Rendered in the error colour; used for removals and deletions.
  final bool destructive;

  /// A small muted note after the label, e.g. the shelf a title is saved in.
  final String? trailing;
}

/// The one long-press surface: the title's cover and name over a short list of
/// contextual actions. Every card in the app opens this, with its own set.
Future<void> showCardActions(
  BuildContext context, {
  required String title,
  required String coverUrl,
  required List<CardAction> actions,
  String? subtitle,
}) {
  return AppSheets.show<void>(
    context,
    title: title,
    subtitle: subtitle,
    showHeader: false,
    body: _CardActions(
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
      actions: actions,
    ),
  );
}

class _CardActions extends StatelessWidget {
  const _CardActions({
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.actions,
  });

  final String title;
  final String? subtitle;
  final String coverUrl;
  final List<CardAction> actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double ratio = MediaQuery.devicePixelRatioOf(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              AppNetworkImage(
                url: coverUrl,
                width: 44,
                height: 66,
                radius: AppRadii.small,
                cacheWidth: (44 * ratio).round(),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        softWrap: true,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.5,
          color: scheme.onSurface.withValues(alpha: 0.08),
        ),
        for (final CardAction action in actions)
          _CardActionTile(action: action),
        const SizedBox(height: AppSpacing.xs),
      ],
    );
  }
}

/// A row that pops the sheet on its own navigator before the action runs.
class _CardActionTile extends StatelessWidget {
  const _CardActionTile({required this.action});

  final CardAction action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color foreground = action.destructive
        ? scheme.error
        : scheme.onSurface;

    return ListTile(
      leading: Icon(
        action.icon,
        size: 20,
        color: action.destructive ? scheme.error : scheme.onSurfaceVariant,
      ),
      // An action name is a short label: it wraps, it is never cut.
      title: Text(
        action.label,
        softWrap: true,
        style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
      ),
      trailing: action.trailing == null
          ? null
          : Text(
              action.trailing!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
      onTap: () {
        final FutureOr<void> Function() run = action.onSelected;
        Navigator.of(context).pop();
        unawaited(
          Future<void>.sync(() async {
            await run();
          }),
        );
      },
    );
  }
}

