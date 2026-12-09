import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/updates/update_sheet.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';

/// Checks the release channel once per launch, without holding up the first
/// frame, and floats the update card when a newer build exists.
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  bool _presenting = false;
  bool _checking = false;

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
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted || _checking || _presenting) return;
    _checking = true;
    final UpdateCheckResult result = await UpdateService.instance.check();
    _checking = false;
    final UpdateCheck? check = result.check;
    if (!mounted || !result.hasUpdate || check == null || _presenting) return;
    _presenting = true;
    final AppLocalizations l10n = AppLocalizations.of(context);
    NotificationService.instance.showUpdateAvailable(
      title: l10n.updateAvailableTitle,
      body: l10n.updateAvailableBody(check.manifest.version),
    );
    await UpdateSheet.show(context, check);
    _presenting = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
