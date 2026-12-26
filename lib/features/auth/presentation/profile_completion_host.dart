import 'dart:async';

import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/profile_completion_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The completion route: exactly one floating step-by-step sheet. Repeated auth
/// listener callbacks or rebuilds can never stack a second sheet.
class ProfileCompletionHost extends ConsumerStatefulWidget {
  const ProfileCompletionHost({super.key});

  @override
  ConsumerState<ProfileCompletionHost> createState() =>
      _ProfileCompletionHostState();
}

class _ProfileCompletionHostState extends ConsumerState<ProfileCompletionHost> {
  bool _opening = false;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_open()));
  }

  Future<void> _open() async {
    if (!mounted || _opening || _sheetOpen) return;
    _opening = true;
    try {
      _sheetOpen = true;
      await AppSheets.raw<void>(
        context,
        dismissible: false,
        builder: (BuildContext sheetContext) => ProfileCompletionSheet(
          onCompleted: () {
            if (Navigator.of(sheetContext).canPop()) {
              Navigator.of(sheetContext).pop();
            }
          },
        ),
      );
    } finally {
      _sheetOpen = false;
      _opening = false;
    }
    if (!mounted) return;
    final AccountState state = accountStateOf(
      ref.read(authControllerProvider).asData?.value,
    );
    switch (state) {
      case AccountState.deletionPending:
        context.go(AppRoutes.deleting);
      case AccountState.profileUnknown:
        context.go(AppRoutes.profileUnknown);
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

  void _closeSheetIfOpen() {
    if (!_sheetOpen || !mounted) return;
    _sheetOpen = false;
    final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
    if (navigator.canPop()) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (
      AsyncValue<AppUser?>? previous,
      AsyncValue<AppUser?> next,
    ) {
      final AppUser? user = next.asData?.value;
      if (user == null || user.isGuest) {
        _closeSheetIfOpen();
      }
    });
    return Scaffold(
      // A real surface behind the floating sheet, never a black page.
      backgroundColor: AppColors.transparent,
      body: SizedBox.expand(child: ColoredBox(color: scheme.surface.withValues(alpha: 0))),
    );
  }
}
