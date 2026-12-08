import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/updates/update_sheet.dart';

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

  @override
  void initState() {
    super.initState();
    // After the first frame: start-up, theme and session are settled before a
    // network check can put a card on top of them.
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    if (!mounted) return;
    final UpdateCheckResult result = await UpdateService.instance.check();
    final UpdateCheck? check = result.check;
    if (!mounted || !result.hasUpdate || check == null || _presenting) return;
    _presenting = true;
    await UpdateSheet.show(context, check);
    _presenting = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
