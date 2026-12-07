import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';

/// A live day/hour/minute/second countdown to a cooldown's end.
///
/// It ticks in its own widget once a second, so the sheet around it never
/// rebuilds; every digit goes through [AppNumbers] and uses tabular figures, so
/// the line cannot jiggle. At zero it says so and calls [onUnlocked] once.
class CooldownCountdown extends ConsumerStatefulWidget {
  const CooldownCountdown({
    required this.until,
    this.onUnlocked,
    this.clock,
    super.key,
  });

  final DateTime until;
  final VoidCallback? onUnlocked;

  /// For tests: a fake clock to prove the tick and the unlock.
  final DateTime Function()? clock;

  @override
  ConsumerState<CooldownCountdown> createState() => _CooldownCountdownState();
}

class _CooldownCountdownState extends ConsumerState<CooldownCountdown> {
  Timer? _ticker;
  bool _unlocked = false;

  DateTime _now() => widget.clock?.call() ?? DateTime.now();

  Duration get remaining {
    final Duration left = widget.until.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onTick() {
    if (!mounted) return;
    final Duration left = remaining;
    if (left == Duration.zero && !_unlocked) {
      _unlocked = true;
      setState(() {});
      widget.onUnlocked?.call();
      _ticker?.cancel();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final ThemeData theme = Theme.of(context);
    final Duration left = remaining;

    if (left == Duration.zero) {
      return Text(
        l10n.cooldownCanChangeNow,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final List<(int, String)> parts = <(int, String)>[
      (left.inDays, l10n.unitDay),
      (left.inHours % 24, l10n.unitHour),
      (left.inMinutes % 60, l10n.unitMinute),
      (left.inSeconds % 60, l10n.unitSecond),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (int i = 0; i < parts.length; i++) ...<Widget>[
          if (i > 0)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.xxs,
              ),
              child: Text(
                ':',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          _Cell(
            value: numbers.text(parts[i].$1.toString()),
            label: parts[i].$2,
          ),
        ],
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
