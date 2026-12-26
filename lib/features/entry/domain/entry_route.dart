import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';

/// Pure, local-only decision of where the entry stage goes when the splash
/// state ends. It never waits for the network; when the session is still
/// restoring it proceeds with the cached complete-profile marker and lets the
/// router corrections land afterwards.
String decideEntryRoute({
  required String? notificationPath,
  required bool setupDone,
  required int lastTab,
  required bool sessionResolved,
  required AppUser? user,
  required bool cachedCompleteProfile,
}) {
  const List<String> tabs = <String>[
    AppRoutes.latest,
    AppRoutes.explore,
    AppRoutes.library,
    AppRoutes.settings,
  ];
  final int tab = lastTab.clamp(0, tabs.length - 1);
  if (notificationPath != null) return notificationPath;
  if (!setupDone) return AppRoutes.setup;
  if (sessionResolved) {
    return switch (accountStateOf(user)) {
      AccountState.deletionPending => AppRoutes.deleting,
      AccountState.profileUnknown => AppRoutes.profileUnknown,
      AccountState.authenticatedUnverified => AppRoutes.verifyEmail,
      AccountState.verifiedProfileIncomplete => AppRoutes.complete,
      AccountState.complete || AccountState.guest => tabs[tab],
      AccountState.signedOut => AppRoutes.signIn,
    };
  }
  return cachedCompleteProfile ? tabs[tab] : AppRoutes.signIn;
}
