import 'package:anilord/core/router/app_navigator.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_shell.dart';
import 'package:anilord/core/widgets/route_error_screen.dart';
import 'package:anilord/core/widgets/shell_navigator_container.dart';
import 'package:anilord/core/widgets/tab_scroll_controllers.dart';
import 'package:anilord/features/auth/domain/account_state.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/email_verification_screen.dart';
import 'package:anilord/features/auth/presentation/forgot_password_screen.dart';
import 'package:anilord/features/auth/presentation/profile_completion_host.dart';
import 'package:anilord/features/auth/presentation/progressive_register_screen.dart';
import 'package:anilord/features/auth/presentation/sign_in_screen.dart';
import 'package:anilord/features/details/presentation/anime_details_screen.dart';
import 'package:anilord/features/downloads/presentation/downloads_screen.dart';
import 'package:anilord/features/explore/presentation/explore_screen.dart';
import 'package:anilord/features/latest/presentation/latest_screen.dart';
import 'package:anilord/features/library/presentation/library_screen.dart';
import 'package:anilord/features/notifications/presentation/notifications_screen.dart';
import 'package:anilord/features/player/domain/player_launch.dart';
import 'package:anilord/features/player/presentation/player_screen.dart';
import 'package:anilord/features/profile/presentation/profile_screen.dart';
import 'package:anilord/features/settings/presentation/legal_screens.dart';
import 'package:anilord/features/settings/presentation/settings_screen.dart';
import 'package:anilord/features/setup/presentation/setup_screen.dart';
import 'package:anilord/features/splash/presentation/splash_screen.dart';
import 'package:anilord/features/watch_stats/presentation/watch_stats_screen.dart';
import 'package:animations/animations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The system «reduce animations» setting: a route that would move is simply
/// shown, with the same calm surface and no travel.
bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// The first-run destination: the mark flies from the splash centre to the
/// setup header in one 600ms easeInOutCubic motion while the page fades in.
Page<void> _logoTransition(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 600),
    reverseTransitionDuration: const Duration(milliseconds: 400),
    child: child,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          if (_reduceMotion(context)) return child;
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: const Interval(0.15, 1, curve: Curves.easeInOutCubic),
            ),
            child: child,
          );
        },
  );
}

abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String signIn = '/auth/sign-in';
  static const String register = '/auth/register';
  static const String forgotPassword = '/auth/forgot-password';
  static const String verifyEmail = '/auth/verify-email';
  static const String complete = '/auth/complete';

  static const String latest = '/latest';
  static const String explore = '/explore';
  static const String library = '/library';
  static const String settings = '/settings';
  static const String watchStats = '/stats';
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String setup = '/setup';
  static const String privacy = '/privacy';
  static const String terms = '/terms';
  static const String helpGuide = '/help/guide';
  static const String helpFaq = '/help/faq';
}

/// Pure guard for the current session state and requested path. The router
/// calls this on every navigation and session change; tests assert it directly.
String? sessionRedirect({
  required AccountState accountState,
  required String path,
  required bool profileComplete,
}) {
  final bool onAuth = isAuthPath(path);
  switch (accountState) {
    case AccountState.signedOut:
      // The first-run setup screen sends itself to sign-in.
      if (path == AppRoutes.setup) return null;
      return onAuth ? null : AppRoutes.signIn;
    case AccountState.guest:
      // A guest may open sign-in, register or recovery to turn the session
      // into a real account, keeping the library and the progress already on
      // the device. The other auth screens stay closed.
      if (path == AppRoutes.signIn ||
          path == AppRoutes.register ||
          path == AppRoutes.forgotPassword) {
        return null;
      }
      return onAuth ? AppRoutes.latest : null;
    case AccountState.authenticatedUnverified:
      // An incomplete account must finish the profile before verification.
      if (!profileComplete) {
        return path == AppRoutes.complete ? null : AppRoutes.complete;
      }
      return path == AppRoutes.verifyEmail ? null : AppRoutes.verifyEmail;
    case AccountState.verifiedProfileIncomplete:
      // While the profile is incomplete, nothing else in the app is
      // reachable — not even the verification screen.
      return path == AppRoutes.complete ? null : AppRoutes.complete;
    case AccountState.complete:
      return onAuth ? AppRoutes.latest : null;
  }
}

/// Bumps the router whenever the session changes, so redirect reruns.
final _authRefreshProvider = Provider<ValueNotifier<int>>((ref) {
  final ValueNotifier<int> refresh = ValueNotifier<int>(0);
  ref.listen<AsyncValue<AppUser?>>(
    authControllerProvider,
    (AsyncValue<AppUser?>? previous, AsyncValue<AppUser?> next) =>
        refresh.value++,
  );
  ref.onDispose(refresh.dispose);
  return refresh;
});

/// The app's single router: the splash decides where to start, the auth
/// screens sit outside the tab shell, and the four tabs keep their own
/// navigator, state and scroll position.
final routerProvider = Provider<GoRouter>((ref) {
  final ValueNotifier<int> refresh = ref.watch(_authRefreshProvider);
  final List<ScrollController> tabScrollControllers = ref.watch(
    tabScrollControllersProvider,
  );

  return GoRouter(
    navigatorKey: appNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    errorBuilder: (BuildContext context, GoRouterState state) =>
        RouteErrorScreen(location: state.uri.toString()),
    redirect: (BuildContext context, GoRouterState state) {
      final String path = state.uri.path;
      if (path == '/') return AppRoutes.splash;
      // The splash screen starts the entrance and leaves on its own timing.
      if (path == AppRoutes.splash) return null;

      final AsyncValue<AppUser?> auth = ref.read(authControllerProvider);
      // The splash is a cold-start destination only. While the session is
      // re-emitting, keep the user exactly where they are instead of tearing
      // the route down to the logo.
      if (auth.isLoading) return null;

      final AccountState accountState = accountStateOf(auth.asData?.value);

      // Never pull an in-progress registration off the register screen;
      // otherwise it restarts at the password step.
      if (path == AppRoutes.register) return null;

      return sessionRedirect(
        accountState: accountState,
        path: path,
        profileComplete: auth.asData?.value?.profileComplete ?? false,
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            NoTransitionPage<void>(
              key: state.pageKey,
              child: const SplashScreen(),
            ),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const PrivacyScreen()),
      ),
      GoRoute(
        path: AppRoutes.terms,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const TermsScreen()),
      ),
      GoRoute(
        path: AppRoutes.helpGuide,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const HelpGuideScreen()),
      ),
      GoRoute(
        path: AppRoutes.helpFaq,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const HelpFaqScreen()),
      ),
      GoRoute(
        path: AppRoutes.setup,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _logoTransition(state, const SetupScreen()),
      ),
      GoRoute(
        path: AppRoutes.signIn,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const SignInScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const ProgressiveRegisterScreen()),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const EmailVerificationScreen()),
      ),
      GoRoute(
        path: AppRoutes.complete,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const ProfileCompletionHost()),
      ),
      GoRoute(
        path: '/anime/:ref',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(
              state,
              AnimeDetailsScreen(opaque: state.pathParameters['ref']),
            ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const ProfileScreen()),
      ),
      GoRoute(
        path: AppRoutes.watchStats,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _authTransition(state, const WatchStatsScreen()),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/downloads',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeTransition(state, const DownloadsScreen()),
      ),
      GoRoute(
        path: '/watch/:episode',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _playerTransition(
              state,
              PlayerScreen(
                opaque: state.pathParameters['episode'],
                launch: state.extra is PlayerLaunch
                    ? state.extra! as PlayerLaunch
                    : null,
              ),
            ),
      ),
      StatefulShellRoute(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) => AppShell(navigationShell: navigationShell),
        navigatorContainerBuilder:
            (
              BuildContext context,
              StatefulNavigationShell navigationShell,
              List<Widget> children,
            ) => ShellNavigatorContainer(
              navigationShell: navigationShell,
              scrollControllers: tabScrollControllers,
              children: children,
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.latest,
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _entranceTransition(state, const LatestScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                builder: (BuildContext context, GoRouterState state) =>
                    const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.library,
                builder: (BuildContext context, GoRouterState state) =>
                    const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (BuildContext context, GoRouterState state) =>
                    const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// The player covers the page in black at once and fades its picture in over
/// 170 ms, so starting an episode never shows a grey veil or a slow crossfade
/// over the details page.
Page<void> _playerTransition(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 170),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (_reduceMotion(context)) return child;
            final Animation<double> cover = CurvedAnimation(
              parent: animation,
              curve: const Interval(0, 0.55, curve: Curves.easeOut),
              reverseCurve: const Interval(0.45, 1, curve: Curves.easeIn),
            );
            final Animation<double> picture = CurvedAnimation(
              parent: animation,
              curve: const Interval(0.3, 1, curve: Curves.easeOutCubic),
              reverseCurve: const Interval(0, 0.7, curve: Curves.easeInCubic),
            );
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                FadeTransition(
                  opacity: cover,
                  child: const ColoredBox(color: Colors.black),
                ),
                FadeTransition(opacity: picture, child: child),
              ],
            );
          },
    );

/// The splash hands over to the first tab with a plain 400ms crossfade.
Page<void> _entranceTransition(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppDurations.slow,
      reverseTransitionDuration: AppDurations.normal,
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (_reduceMotion(context)) return child;
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeInOut,
              ),
              child: child,
            );
          },
    );

/// A calm fade for the title and player screens opened from any card.
Page<void> _fadeTransition(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppDurations.normal,
      reverseTransitionDuration: AppDurations.normal,
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (_reduceMotion(context)) return child;
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: AppCurves.standard,
              ),
              child: child,
            );
          },
    );

/// The shared-axis transition between sign-in, register and recovery.
Page<void> _authTransition(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: AppDurations.normal,
      reverseTransitionDuration: AppDurations.normal,
      transitionsBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (_reduceMotion(context)) return child;
            return SharedAxisTransition(
              animation: animation,
              secondaryAnimation: secondaryAnimation,
              transitionType: SharedAxisTransitionType.horizontal,
              fillColor: Colors.transparent,
              child: child,
            );
          },
    );
