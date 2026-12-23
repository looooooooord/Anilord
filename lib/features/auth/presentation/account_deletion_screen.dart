import 'dart:async';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/profile/presentation/reauth_password_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Resumes an account deletion that was interrupted. It asks for a fresh
/// re-authentication when Firebase requires a recent login, then finishes the
/// remaining steps instead of routing to profile completion.
class AccountDeletionScreen extends ConsumerStatefulWidget {
  const AccountDeletionScreen({super.key});

  @override
  ConsumerState<AccountDeletionScreen> createState() =>
      _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends ConsumerState<AccountDeletionScreen> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_resume()));
  }

  Future<bool> _promptReauth() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    if (user == null) return false;
    final AuthController controller = ref.read(
      authControllerProvider.notifier,
    );
    try {
      if (user.hasProvider('google')) {
        await controller.reauthenticate(google: true);
        return true;
      }
      final String? password = await AppSheets.raw<String>(
        context,
        builder: (BuildContext context) => ReauthPasswordSheet(l10n: l10n),
      );
      if (password == null || password.isEmpty) return false;
      await controller.reauthenticate(password: password);
      return true;
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(
          () => _error = authFailureMessage(
            l10n,
            failure,
            numbers: appNumbersOf(context),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _resume({bool reauthTried = false}) async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).resumeAccountDeletion();
    } on AuthRequiresRecentLoginFailure {
      if (!mounted) return;
      setState(() => _busy = false);
      if (reauthTried) {
        setState(() => _error = l10n.authErrorRequiresRecentLogin);
        return;
      }
      final bool ok = await _promptReauth();
      if (!ok || !mounted) return;
      await _resume(reauthTried: true);
      return;
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = authFailureMessage(
            l10n,
            failure,
            numbers: appNumbersOf(context),
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l10n.authErrorUnknown;
        });
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Scaffold(
      backgroundColor: AppColors.transparent,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_busy)
                Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: scheme.primary,
                    ),
                  ),
                )
              else
                Icon(AppIcons.trash, size: 56, color: scheme.error),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.deletionResumeTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _busy ? l10n.deleteAccountProgressing : l10n.deletionResumeBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (_error != null && _error!.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Text(
                  _error!,
                  key: const ValueKey<String>('deletion-error'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton(
                key: const ValueKey<String>('deletion-resume-retry'),
                onPressed: _busy ? null : _resume,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
