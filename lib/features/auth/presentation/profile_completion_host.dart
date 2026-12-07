import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/google_completion_flow.dart';
import 'package:anilord/features/auth/presentation/progressive_register_screen.dart';

/// The Google completion route: the remaining profile steps open in one
/// floating, non-dismissible sheet. The small sign-out action inside is the
/// only exit besides finishing.
class ProfileCompletionHost extends ConsumerStatefulWidget {
  const ProfileCompletionHost({required this.googleMode, super.key});

  final bool googleMode;

  @override
  ConsumerState<ProfileCompletionHost> createState() =>
      _ProfileCompletionHostState();
}

class _ProfileCompletionHostState extends ConsumerState<ProfileCompletionHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_open()));
  }

  Future<void> _open() async {
    if (!mounted) return;
    await AppSheets.raw<void>(
      context,
      dismissible: false,
      builder: (BuildContext sheetContext) => widget.googleMode
          ? GoogleCompletionFlow(
              onCompleted: () => Navigator.of(sheetContext).pop(),
            )
          : ProgressiveRegisterScreen(
              resumeMode: true,
              inSheet: true,
              onCompleted: () => Navigator.of(sheetContext).pop(),
            ),
    );
    if (!mounted) return;
    final AccountState state = accountStateOf(
      ref.read(authControllerProvider).asData?.value,
    );
    switch (state) {
      case AccountState.complete:
        context.go(AppRoutes.latest);
      case AccountState.authenticatedUnverified:
        context.go(AppRoutes.verifyEmail);
      case AccountState.verifiedProfileIncomplete:
        context.go(AppRoutes.complete);
      case AccountState.guest:
        context.go(AppRoutes.latest);
      case AccountState.signedOut:
        context.go(AppRoutes.signIn);
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.transparent,
      body: SizedBox.shrink(),
    );
  }
}
