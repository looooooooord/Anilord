import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/relative_time.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/devices/data/device_providers.dart';
import 'package:anilord/features/devices/domain/device_record.dart';

/// The signed-in account's devices, live.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  Timer? _tick;
  DateTime _now = DateTime.now();

  /// Set once this screen tried to register the phone itself. A registration
  /// that is refused used to leave an empty list with no reason at all.
  bool _registerTried = false;
  String? _registerError;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Registers this phone when the account has no device document for it, and
  /// keeps the refusal's code on screen instead of hiding it.
  Future<void> _ensureRegistered(String uid) async {
    try {
      await ref.read(deviceRepositoryProvider).register(uid);
      if (!mounted) return;
      setState(() => _registerError = null);
      ref.invalidate(devicesProvider(uid));
    } on Object catch (error) {
      DiagnosticsLog.instance.error('devices', error);
      if (!mounted) return;
      setState(() {
        _registerError = firebaseErrorCode(error) ?? error.runtimeType.toString();
      });
    }
  }

  void _retryRegister(String uid) {
    _registerTried = true;
    unawaited(_ensureRegistered(uid));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? uid =
        ref.watch(authControllerProvider).asData?.value?.id;
    final String? myId = ref.watch(myDeviceIdProvider).asData?.value;
    final AsyncValue<List<DeviceRecord>> devices = uid == null
        ? const AsyncData<List<DeviceRecord>>(<DeviceRecord>[])
        : ref.watch(devicesProvider(uid));

    // An empty list means either "no other devices" or "this phone never
    // landed". The difference is a write, so try it once from here.
    if (uid != null &&
        (devices.asData?.value.isEmpty ?? false) &&
        !_registerTried &&
        _registerError == null) {
      _registerTried = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_ensureRegistered(uid));
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.devicesTitle),
        leading: IconButton(
          icon: Icon(
            Directionality.of(context) == TextDirection.rtl
                ? PhosphorIconsRegular.arrowRight
                : PhosphorIconsRegular.arrowLeft,
          ),
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.settings),
        ),
      ),
      body: DevicesView(
        devices: devices,
        myDeviceId: myId,
        now: _now,
        registerError: _registerError,
        onRetryRegister: uid == null ? null : () => _retryRegister(uid),
        onRetry: () {
          if (uid != null) ref.invalidate(devicesProvider(uid));
        },
        onSignOutThisDevice: () async {
          await ref.read(authControllerProvider.notifier).signOut();
        },
        onSignOutDevice: (DeviceRecord device) async {
          if (uid == null) return;
          try {
            await ref.read(deviceRepositoryProvider).revoke(uid, device.id);
          } on Object {
            if (context.mounted) {
              AppToast.error(context, l10n.syncStatusError);
            }
          }
        },
        onSignOutOthers: () async {
          if (uid == null) return;
          try {
            await ref
                .read(deviceRepositoryProvider)
                .revokeAllOthers(uid);
            if (context.mounted) {
              AppToast.success(context, l10n.signOutOthers);
            }
          } on Object {
            if (context.mounted) {
              AppToast.error(context, l10n.syncStatusError);
            }
          }
        },
      ),
    );
  }
}

/// The list alone, so widget tests can supply the records and clock.
class DevicesView extends StatelessWidget {
  const DevicesView({
    required this.devices,
    required this.myDeviceId,
    required this.now,
    required this.onRetry,
    this.registerError,
    this.onRetryRegister,
    required this.onSignOutThisDevice,
    required this.onSignOutDevice,
    required this.onSignOutOthers,
    super.key,
  });

  final AsyncValue<List<DeviceRecord>> devices;
  final String? myDeviceId;
  final DateTime now;
  final VoidCallback onRetry;

  /// Why this phone could not be registered, when the write was refused.
  final String? registerError;
  final VoidCallback? onRetryRegister;
  final Future<void> Function() onSignOutThisDevice;
  final Future<void> Function(DeviceRecord device) onSignOutDevice;
  final Future<void> Function() onSignOutOthers;

  Future<void> _confirmThen(
    BuildContext context, {
    required String title,
    required String body,
    required Future<void> Function() action,
  }) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: title,
      message: body,
      primaryLabel: l10n.signOutAction,
      primaryValue: true,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      destructive: true,
    );
    if (confirmed == true) await action();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return devices.when(
      loading: () => const _DevicesSkeleton(),
      // The reason is shown, not swallowed: a rules refusal and a lost
      // connection looked exactly the same as an account with no devices.
      error: (Object error, StackTrace stack) =>
          _ErrorState(onRetry: onRetry, code: firebaseErrorCode(error)),
      data: (List<DeviceRecord> items) {
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.devicesEmpty,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (registerError != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      registerError!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (onRetryRegister != null) ...<Widget>[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: onRetryRegister,
                      child: Text(l10n.syncRetry),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: <Widget>[
            for (final DeviceRecord device in items)
              _DeviceTile(
                device: device,
                mine: device.id == myDeviceId,
                now: now,
                onSignOut: () => _confirmThen(
                  context,
                  title: l10n.signOutDeviceTitle,
                  body: l10n.signOutDeviceBody,
                  action: device.id == myDeviceId
                      ? onSignOutThisDevice
                      : () => onSignOutDevice(device),
                ),
              ),
            if (items.any(
              (DeviceRecord device) =>
                  device.id != myDeviceId && !device.revoked,
            ))
              Padding(
                padding: const EdgeInsetsDirectional.only(top: AppSpacing.md),
                child: TextButton.icon(
                  onPressed: () => _confirmThen(
                    context,
                    title: l10n.signOutOthersTitle,
                    body: l10n.signOutOthersBody,
                    action: onSignOutOthers,
                  ),
                  icon: Icon(
                    PhosphorIconsRegular.signOut,
                    size: 18,
                    color: scheme.error,
                  ),
                  label: Text(
                    l10n.signOutOthers,
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.mine,
    required this.now,
    required this.onSignOut,
  });

  final DeviceRecord device;
  final bool mine;
  final DateTime now;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final DateTime? last = device.lastActiveAt;

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: AppRadii.largeShape,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              device.isPhone
                  ? PhosphorIconsRegular.deviceMobile
                  : PhosphorIconsRegular.desktop,
              size: 22,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          device.name.isEmpty ? device.platform : device.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      if (mine) ...<Widget>[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: AppSpacing.xxs,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.12),
                            borderRadius: AppRadii.pillShape,
                          ),
                          child: Text(
                            l10n.thisDevice,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    <String>[
                      device.platform,
                      if (device.appVersion.isNotEmpty) device.appVersion,
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (device.revoked)
                    Text(
                      l10n.deviceSignedOut,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else if (last != null)
                    Text(
                      numbers.text(
                        l10n.lastActiveAt(
                          relativeReleaseTime(
                            context,
                            l10n,
                            last,
                            now,
                            numbers,
                          ),
                        ),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (!device.revoked)
              TextButton(
                onPressed: onSignOut,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.error,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.xs,
                  ),
                  textStyle: theme.textTheme.labelMedium,
                ),
                child: Text(l10n.signOutAction),
              ),
          ],
        ),
      ),
    );
  }
}

class _DevicesSkeleton extends StatelessWidget {
  const _DevicesSkeleton();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: <Widget>[
        for (int i = 0; i < 4; i++)
          Container(
            height: 72,
            margin: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
              borderRadius: AppRadii.largeShape,
            ),
          ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry, this.code});

  final VoidCallback onRetry;
  final String? code;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              PhosphorIconsRegular.cloudSlash,
              size: 28,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.devicesError,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (code != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                code!,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            TextButton(onPressed: onRetry, child: Text(l10n.syncRetry)),
          ],
        ),
      ),
    );
  }
}
