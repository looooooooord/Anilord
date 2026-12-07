import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/player/data/device_status.dart';
import 'package:anilord/features/player/domain/player_clock.dart';

/// The time and the remaining battery, in the player's top bar.
///
/// It owns both its timers so nothing else rebuilds with them: the clock wakes
/// on the minute boundary, the battery is read once and then once a minute,
/// and both stop the moment the controls are hidden or the player leaves.
class PlayerStatusClock extends StatefulWidget {
  const PlayerStatusClock({
    this.active = true,
    this.nowProvider,
    this.batteryProvider,
    super.key,
  });

  /// Whether the controls — and so this — are on screen.
  final bool active;

  @visibleForTesting
  final DateTime Function()? nowProvider;

  @visibleForTesting
  final Future<DeviceBattery?> Function()? batteryProvider;

  @override
  State<PlayerStatusClock> createState() => _PlayerStatusClockState();
}

class _PlayerStatusClockState extends State<PlayerStatusClock> {
  Timer? _clockTimer;
  Timer? _batteryTimer;
  DateTime? _now;
  DeviceBattery? _battery;

  DateTime _reading() {
    final DateTime Function()? custom = widget.nowProvider;
    return custom != null ? custom() : DateTime.now();
  }

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(covariant PlayerStatusClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _restart();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _batteryTimer?.cancel();
    super.dispose();
  }

  void _restart() {
    _clockTimer?.cancel();
    _batteryTimer?.cancel();
    if (!widget.active) return;
    setState(() => _now = _reading());
    _scheduleMinute();
    unawaited(_readBattery());
    _batteryTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(_readBattery()),
    );
  }

  /// Wakes exactly when the displayed minute changes, never on a frame.
  void _scheduleMinute() {
    final DateTime current = _reading();
    final Duration wait = nextMinute(current).difference(current);
    _clockTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (!mounted) return;
      setState(() => _now = _reading());
      _scheduleMinute();
    });
  }

  Future<void> _readBattery() async {
    final Future<DeviceBattery?> Function()? custom = widget.batteryProvider;
    final DeviceBattery? next = custom != null
        ? await custom()
        : await DeviceStatus.battery();
    if (!mounted || next == null) return;
    if (_battery?.level == next.level &&
        _battery?.charging == next.charging) {
      return;
    }
    setState(() => _battery = next);
  }

  static IconData _iconFor(DeviceBattery battery) {
    if (battery.charging) return PhosphorIconsRegular.batteryCharging;
    if (battery.level >= 90) return PhosphorIconsRegular.batteryFull;
    if (battery.level >= 60) return PhosphorIconsRegular.batteryHigh;
    if (battery.level >= 35) return PhosphorIconsRegular.batteryMedium;
    if (battery.level >= 15) return PhosphorIconsRegular.batteryLow;
    return PhosphorIconsRegular.batteryEmpty;
  }

  @override
  Widget build(BuildContext context) {
    // Hidden controls carry no clock: nothing is read and nothing is drawn.
    if (!widget.active) return const SizedBox.shrink();
    final ThemeData theme = Theme.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final DateTime now = _now ?? _reading();
    final String time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(now),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final DeviceBattery? battery = _battery;
    final TextStyle style = AppTextStyles.numeric(
      theme.textTheme.labelSmall?.copyWith(
        color: Colors.white.withValues(alpha: 0.72),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (battery != null) ...<Widget>[
          Icon(
            _iconFor(battery),
            size: 15,
            color: Colors.white.withValues(alpha: 0.72),
          ),
          const SizedBox(width: 2),
          Text('${numbers.text('${battery.level}')}%', style: style),
          const SizedBox(width: AppSpacing.xs),
        ],
        Text(time, style: style),
      ],
    );
  }
}
