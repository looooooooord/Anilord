import 'dart:async';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_buttons.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  bool _submitted = false;
  bool _obscure = true;
  _Action? _pending;

  bool get _busy => _pending != null;

  @override
  void initState() {
    super.initState();
    // A session that ended elsewhere (deleted account) leaves one notice.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prefs = ref.read(sharedPreferencesProvider);
      if (prefs.getBool('auth.sessionEnded') != true) return;
      unawaited(prefs.setBool('auth.sessionEnded', false));
      showAuthMessage(context, AppLocalizations.of(context).authSessionEnded);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() => _submitted = true);
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _pending = _Action.email);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signInWithEmail(_email.text.trim(), _password.text);
    } on AuthFailure catch (failure) {
      _show(failure);
    } finally {
      _finish();
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_busy) return;
    setState(() => _pending = _Action.google);
    try {
      await ref.read(authControllerProvider.notifier).signInWithGoogle();
      if (mounted) {
        AppToast.success(context, AppLocalizations.of(context).googleSignedIn);
      }
    } on AuthFailure catch (failure) {
      _show(failure);
    } finally {
      _finish();
    }
  }

  Future<void> _continueAsGuest() async {
    if (_busy) return;
    setState(() => _pending = _Action.guest);
    try {
      await ref.read(authControllerProvider.notifier).continueAsGuest();
      if (mounted) context.go(AppRoutes.latest);
    } on AuthFailure catch (failure) {
      _show(failure);
    } finally {
      _finish();
    }
  }

  void _show(AuthFailure failure) {
    if (!mounted) return;
    // A cancelled Google flow is not an error: a short, neutral toast only.
    if (failure is AuthGoogleCancelledFailure) {
      AppToast.show(context, AppLocalizations.of(context).googleCancelledToast);
      return;
    }
    if (failure is AuthAccountExistsWithDifferentCredentialFailure) {
      final String email = (failure.email ?? _email.text).trim();
      unawaited(_linkGoogle(email));
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    showAuthMessage(
      context,
      authFailureMessage(l10n, failure, numbers: appNumbersOf(context)),
    );
  }

  /// Google found an email account: ask for its password, sign in and link.
  Future<void> _linkGoogle(String email) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _Link? answer = await AppSheets.raw<_Link>(
      context,
      builder: (BuildContext context) =>
          _LinkGoogleSheet(email: email, l10n: l10n),
    );
    if (answer == null || !mounted) return;
    setState(() => _pending = _Action.google);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .completeGoogleLink(email: email, password: answer.password);
    } on AuthFailure catch (failure) {
      _show(failure);
    } finally {
      _finish();
    }
  }

  void _finish() {
    if (mounted) setState(() => _pending = null);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool offline = ref.watch(offlineProvider);

    return AuthScaffold(
      children: [
        Center(
          child: Image.asset(
            'assets/branding/logo_cutout.png',
            width: 96,
            fit: BoxFit.contain,
          ),
        ).animate().fadeIn(duration: 350.ms, curve: AppCurves.standard),
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.signInTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ).animate().fadeIn(
          delay: 60.ms,
          duration: 320.ms,
          curve: AppCurves.standard,
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (offline)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
            child: Row(
              children: <Widget>[
                Icon(
                  PhosphorIconsRegular.wifiSlash,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l10n.authOfflineNotice,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        AutofillGroup(
              child: Form(
                key: _formKey,
                autovalidateMode: _submitted
                    ? AutovalidateMode.always
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuthTextField(
                      controller: _email,
                      focusNode: _emailFocus,
                      label: l10n.labelEmail,
                      icon: PhosphorIconsRegular.envelopeSimple,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const <String>[AutofillHints.email],
                      enabled: !_busy,
                      nextFocus: _passwordFocus,
                      validator: (String? value) => validateEmail(l10n, value),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AuthTextField(
                      controller: _password,
                      focusNode: _passwordFocus,
                      label: l10n.labelPassword,
                      icon: PhosphorIconsRegular.lockSimple,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      autofillHints: const <String>[AutofillHints.password],
                      enabled: !_busy,
                      visibilityLabel: l10n.passwordVisibility,
                      onToggleVisibility: () =>
                          setState(() => _obscure = !_obscure),
                      onFieldSubmitted: (_) => _signIn(),
                      validator: (String? value) =>
                          validatePassword(l10n, value),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: _busy || offline
                            ? null
                            : () => context.push(AppRoutes.forgotPassword),
                        style: TextButton.styleFrom(
                          textStyle: theme.textTheme.labelMedium,
                        ),
                        child: Text(l10n.forgotPassword),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .animate()
            .fadeIn(delay: 100.ms, duration: 300.ms, curve: AppCurves.standard),
        const SizedBox(height: AppSpacing.sm),
        AuthPrimaryButton(
          label: l10n.signInAction,
          loading: _pending == _Action.email,
          onPressed: _busy || offline ? null : _signIn,
        ).animate().fadeIn(
          delay: 140.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: AuthOrDivider(label: l10n.orDivider),
        ).animate().fadeIn(
          delay: 180.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        AuthGoogleButton(
          label: l10n.continueWithGoogle,
          loading: _pending == _Action.google,
          enabled: !_busy && !offline,
          onPressed: _signInWithGoogle,
        ).animate().fadeIn(
          delay: 220.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: _busy ? null : _continueAsGuest,
          style: TextButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            foregroundColor: theme.colorScheme.onSurfaceVariant,
            textStyle: theme.textTheme.labelMedium,
          ),
          child: _pending == _Action.guest
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              : Text(l10n.continueAsGuest),
        ).animate().fadeIn(
          delay: 250.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        const SizedBox(height: AppSpacing.md),
        AuthFooterPrompt(
          prompt: l10n.noAccountPrompt,
          action: l10n.noAccountAction,
          onPressed: _busy ? null : () => context.push(AppRoutes.register),
        ).animate().fadeIn(
          delay: 280.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
      ],
    );
  }
}

enum _Action { email, google, guest }

/// The password answered by the Google conflict sheet.
class _Link {
  const _Link(this.password);

  final String password;
}

/// Asks for the password when Google found an email account with the same
/// address, so the two credentials can be linked instead of failing.
class _LinkGoogleSheet extends StatefulWidget {
  const _LinkGoogleSheet({required this.email, required this.l10n});

  final String email;
  final AppLocalizations l10n;

  @override
  State<_LinkGoogleSheet> createState() => _LinkGoogleSheetState();
}

class _LinkGoogleSheetState extends State<_LinkGoogleSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(_Link(_password.text));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = widget.l10n;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        child: AutofillGroup(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  l10n.authLinkGoogleTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.authLinkGoogleBody(widget.email),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AuthTextField(
                  controller: _password,
                  label: l10n.labelPassword,
                  icon: PhosphorIconsRegular.lockSimple,
                  obscureText: _obscure,
                  autofillHints: const <String>[AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  visibilityLabel: l10n.passwordVisibility,
                  onToggleVisibility: () =>
                      setState(() => _obscure = !_obscure),
                  onFieldSubmitted: (_) => _submit(),
                  validator: (String? value) => validatePassword(l10n, value),
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                    textStyle: theme.textTheme.labelLarge,
                  ),
                  child: Text(l10n.linkAction),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
