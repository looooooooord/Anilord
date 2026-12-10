import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/updates/update_sheet.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';

/// Checks the release channel once per launch, without holding up the first
/// frame, and floats the update card when a newer build exists.
///
/// The gate sits above the router, so it cannot show a dialog from its own
/// context: the root navigator's overlay is the host. A check that arrives
/// while the navigator is not ready is kept, not dropped, and presented as
/// soon as the first route is on screen.
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  bool _presenting = false;
  bool _checking = false;
  UpdateCheck? _pending;
  Timer? _retry;

  /// Asks again when the app comes back to the front: a release published
  /// while the app stayed open would otherwise wait for the next launch. The
  /// service keeps this to one call per [kUpdateCheckInterval].
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _check);
    // After the first frame: start-up, theme and session are settled before a
    // network check can put a card on top of them.
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _retry?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted || _checking || _presenting) return;
    _checking = true;
    final UpdateCheckResult result = await UpdateService.instance.check();
    _checking = false;
    if (!mounted) return;
    if (result.hasUpdate && result.check != null) {
      _pending = result.check;
    }
    await _presentPending();
  }

  Future<void> _presentPending() async {
    final UpdateCheck? check = _pending;
    if (check == null || _presenting || !mounted) return;
    final BuildContext? host = appNavigatorKey.currentState?.overlay?.context;
    if (host == null) {
      // The router's first route is not mounted yet. Leave the check pending
      // and try again shortly instead of losing it behind the 30-minute gate.
      _retry?.cancel();
      _retry = Timer(const Duration(milliseconds: 600), () {
        if (mounted) unawaited(_presentPending());
      });
      return;
    }
    _presenting = true;
    final AppLocalizations l10n = AppLocalizations.of(host);
    await NotificationService.instance.showUpdateAvailable(
      title: l10n.updateAvailableTitle,
      body: l10n.updateAvailableBody(check.manifest.version),
    );
    try {
      if (!host.mounted) return;
      await UpdateSheet.show(host, check);
      _pending = null;
    } on Object {
      // A dialog that could not open stays pending for the next resume.
    } finally {
      _presenting = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
