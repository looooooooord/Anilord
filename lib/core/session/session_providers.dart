import 'package:anilord/core/session/session_scope.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The scope of the running session.
///
/// Every provider that reads user data watches this, so a scope change
/// (sign-out, a different account signing in, a guest session ending) rebuilds
/// it from the new scope instead of keeping the previous account's state.
final sessionScopeProvider = Provider<SessionScope>((ref) {
  final AppUser? user = ref.watch(authControllerProvider).asData?.value;
  return SessionScope.forUser(user);
});
