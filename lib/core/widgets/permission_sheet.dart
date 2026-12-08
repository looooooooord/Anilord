import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/system/app_permissions.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

/// The permission walk: one floating card per permission, in order, each one
/// asked for only when its card is on screen. Anything already granted is
/// skipped, so the walk never repeats a question the system has answered.
class PermissionSheet extends StatefulWidget {
  const PermissionSheet({required this.steps, super.key});

  final List<PermissionStep> steps;

  /// Shows the walk when at least one permission is still missing. It is shown
  /// once per session and never blocks the app.
  static Future<void> showIfNeeded(BuildContext context) async {
    if (_shownThisSession) return;
    final AppPermissions permissions = const AppPermissions();
    final List<PermissionStep> pending = <PermissionStep>[];
    for (final PermissionStep step in kPermissionSteps) {
      if (!await permissions.isGranted(step.permission)) pending.add(step);
    }
    _shownThisSession = true;
    if (pending.isEmpty || !context.mounted) return;
    await AppSheets.centered<void>(
      context,
      dismissible: true,
      builder: (BuildContext sheetContext) =>
          PermissionSheet(steps: pending),
    );
  }

  static bool _shownThisSession = false;

  @override
  State<PermissionSheet> createState() => _PermissionSheetState();
}

class _PermissionSheetState extends State<PermissionSheet> {
  final AppPermissions _permissions = const AppPermissions();

  int _index = 0;
  bool _busy = false;
  bool _denied = false;
  bool _waitingForSettings = false;
  AppLifecycleListener? _lifecycle;

  PermissionStep get _step => widget.steps[_index];

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _recheck);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  /// A stage that opens the system settings is answered when the user returns,
  /// not while the card is on screen.
  Future<void> _recheck() async {
    if (!_waitingForSettings || !mounted) return;
    final bool granted = await _permissions.isGranted(_step.permission);
    if (!mounted || !granted) return;
    setState(() {
      _waitingForSettings = false;
      _denied = false;
      _advance();
    });
  }

  void _advance() {
    if (_index + 1 >= widget.steps.length) {
      Navigator.of(context, rootNavigator: true).maybePop();
      return;
    }
    _index++;
  }

  Future<void> _allow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _denied = false;
    });
    final bool asked = await _permissions.request(_step.permission);
    final bool granted =
        asked || await _permissions.isGranted(_step.permission);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (granted) {
        _waitingForSettings = false;
        _advance();
      } else if (_step.permission == AppPermission.background ||
          _step.permission == AppPermission.battery ||
          _step.permission == AppPermission.installApps) {
        // The answer lives in the system settings; wait until the user is back.
        _waitingForSettings = true;
      } else {
        _denied = true;
      }
    });
  }

  void _later() {
    setState(() {
      _denied = false;
      _waitingForSettings = false;
      _advance();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool opensSettings =
        _step.permission == AppPermission.background ||
        _step.permission == AppPermission.battery ||
        _step.permission == AppPermission.installApps;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _icon(),
                  size: 26,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.permissionsTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.permissionsStep(
                        _index + 1,
                        widget.steps.length,
                      ),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).maybePop(),
                icon: const Icon(PhosphorIconsRegular.x, size: 20),
                tooltip: l10n.permissionsLater,
                style: IconButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            _title(l10n),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            _body(l10n),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
          if (_denied) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Icon(
                  PhosphorIconsRegular.warningCircle,
                  size: 16,
                  color: scheme.error,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    l10n.permissionsDenied,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          _Steps(
            count: widget.steps.length,
            current: _index,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              TextButton(
                onPressed: _busy ? null : _later,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                ),
                child: Text(l10n.permissionsLater),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _busy ? null : _allow,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  shape: const StadiumBorder(),
                ),
                child: _busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(
                        opensSettings
                            ? l10n.permissionsOpenSettings
                            : l10n.permissionsAllow,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _icon() => switch (_step.permission) {
    AppPermission.notifications => PhosphorIconsRegular.bell,
    AppPermission.storage => PhosphorIconsRegular.hardDrives,
    AppPermission.installApps => PhosphorIconsRegular.downloadSimple,
    AppPermission.background => PhosphorIconsRegular.arrowsClockwise,
    AppPermission.battery => PhosphorIconsRegular.batteryCharging,
  };

  String _title(AppLocalizations l10n) => switch (_step.permission) {
    AppPermission.notifications => l10n.permissionNotificationsTitle,
    AppPermission.storage => l10n.permissionStorageTitle,
    AppPermission.installApps => l10n.permissionInstallTitle,
    AppPermission.background => l10n.permissionBackgroundTitle,
    AppPermission.battery => l10n.permissionBatteryTitle,
  };

  String _body(AppLocalizations l10n) => switch (_step.permission) {
    AppPermission.notifications => l10n.permissionNotificationsBody,
    AppPermission.storage => l10n.permissionStorageBody,
    AppPermission.installApps => l10n.permissionInstallBody,
    AppPermission.background => l10n.permissionBackgroundBody,
    AppPermission.battery => l10n.permissionBatteryBody,
  };
}

/// One dot per permission: filled behind the current one, tinted ahead of it.
class _Steps extends StatelessWidget {
  const _Steps({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        for (int index = 0; index < count; index++)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: index == count - 1 ? 0 : AppSpacing.xxs,
              ),
              child: AnimatedContainer(
                duration: AppDurations.fast,
                curve: AppCurves.standard,
                height: 4,
                decoration: BoxDecoration(
                  color: index <= current
                      ? scheme.primary
                      : scheme.surfaceContainerHighest,
                  borderRadius: AppRadii.pillShape,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
