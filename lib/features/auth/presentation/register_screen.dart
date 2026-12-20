import 'dart:async';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_buttons.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:anilord/features/auth/presentation/widgets/username_field.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _displayName = TextEditingController();
  final TextEditingController _username = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final FocusNode _displayNameFocus = FocusNode();
  final FocusNode _usernameFocus = FocusNode();
  final GlobalKey<UsernameFieldState> _usernameFieldKey =
      GlobalKey<UsernameFieldState>();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmFocus = FocusNode();

  bool _submitted = false;
  bool _obscure = true;
  _Action? _pending;

  String _verifiedUsername = '';

  bool get _busy => _pending != null;

  @override
  void dispose() {
    _displayName.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _displayNameFocus.dispose();
    _usernameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (_verifiedUsername.isEmpty ||
        _verifiedUsername != normalizeUsername(_username.text)) {
      _show(const AuthUsernameTakenFailure());
      return;
    }
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _pending = _Action.email);

    final String password = _password.text;
    if (password != _confirm.text) {
      setState(() => _pending = null);
      form.validate();
      return;
    }

    try {
      await ref
          .read(authControllerProvider.notifier)
          .registerWithEmail(
            displayName: _displayName.text.trim(),
            username: _username.text.trim(),
            email: _email.text.trim(),
            password: password,
          );
    } on AuthFailure catch (failure) {
      if (failure is AuthEmailInUseFailure) {
        await _offerResume(password);
      } else {
        if (failure is AuthUsernameTakenFailure) {
          setState(() => _verifiedUsername = '');
          _usernameFieldKey.currentState?.markTaken();
        }
        _show(failure);
      }
    } finally {
      _finish();
    }
  }

  /// An address that already exists is not a dead end: the account may be a
  /// registration that never finished, and signing in resumes it at its first
  /// missing step instead of showing a blank form again.
  Future<void> _offerResume(String password) async {
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? resume = await AppSheets.dialog<bool>(
      context,
      title: l10n.registerEmailInUseResumeTitle,
      message: l10n.registerEmailInUseResumeBody,
      primaryLabel: l10n.registerResumeAction,
      primaryValue: true,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
    );
    if (resume != true || !mounted) return;

    setState(() => _pending = _Action.email);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signInWithEmail(_email.text.trim(), password);
      // The account state machine routes on to the step still missing.
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      _show(failure);
      if (failure is AuthInvalidCredentialsFailure) {
        final bool? reset = await AppSheets.dialog<bool>(
          context,
          title: l10n.forgotPassword,
          message: l10n.forgotPasswordHint,
          primaryLabel: l10n.forgotPassword,
          primaryValue: true,
          secondaryLabel: l10n.cancel,
          secondaryValue: false,
        );
        if (reset == true && mounted) context.push(AppRoutes.forgotPassword);
      }
    } finally {
      _finish();
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_busy) return;
    setState(() => _pending = _Action.google);
    try {
      await ref.read(authControllerProvider.notifier).signInWithGoogle();
    } on AuthFailure catch (failure) {
      _show(failure);
    } finally {
      _finish();
    }
  }

  void _show(AuthFailure failure) {
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    showAuthMessage(context, authFailureMessage(
            l10n,
            failure,
            numbers: appNumbersOf(context),
          ));
  }

  void _finish() {
    if (mounted) setState(() => _pending = null);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.signIn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    return AuthScaffold(
      showBack: true,
      onBack: _back,
      children: [
        const SizedBox(height: AppSpacing.xl),
        Text(
          l10n.registerTitle,
          style: theme.textTheme.headlineMedium,
        ).animate().fadeIn(duration: 320.ms, curve: AppCurves.standard),
        const SizedBox(height: AppSpacing.xxl),
        Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.always
              : AutovalidateMode.disabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                controller: _displayName,
                focusNode: _displayNameFocus,
                label: l10n.labelDisplayName,
                icon: PhosphorIconsRegular.user,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.name],
                enabled: !_busy,
                nextFocus: _usernameFocus,
                validator: (String? value) => validateDisplayName(l10n, value),
              ),
              const SizedBox(height: AppSpacing.sm),
              UsernameField(
                key: _usernameFieldKey,
                controller: _username,
                focusNode: _usernameFocus,
                initialUsername: _verifiedUsername,
                displayNameHint: _displayName.text.trim(),
                label: l10n.labelUsername,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
                nextFocus: _emailFocus,
                onStatusChanged: (String available) {
                  if (available != _verifiedUsername) {
                    setState(() => _verifiedUsername = available);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.sm),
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
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.newPassword],
                enabled: !_busy,
                nextFocus: _confirmFocus,
                visibilityLabel: l10n.passwordVisibility,
                onToggleVisibility: () => setState(() => _obscure = !_obscure),
                validator: (String? value) => validatePassword(l10n, value),
              ),
              const SizedBox(height: AppSpacing.sm),
              AuthTextField(
                controller: _confirm,
                focusNode: _confirmFocus,
                label: l10n.labelConfirmPassword,
                icon: PhosphorIconsRegular.lockSimple,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                enabled: !_busy,
                onFieldSubmitted: (_) => _register(),
                validator: (String? value) => validateConfirmPassword(
                  l10n,
                  value,
                  password: _password.text,
                ),
              ),
            ],
          ),
        ).animate().fadeIn(
          delay: 80.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        const SizedBox(height: AppSpacing.xl),
        AuthPrimaryButton(
          label: l10n.registerAction,
          loading: _pending == _Action.email,
          onPressed:
              _busy ||
                  _verifiedUsername.isEmpty ||
                  _verifiedUsername != normalizeUsername(_username.text)
              ? null
              : _register,
        ).animate().fadeIn(
          delay: 160.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: AuthOrDivider(label: l10n.orDivider),
        ).animate().fadeIn(
          delay: 190.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        AuthGoogleButton(
          label: l10n.continueWithGoogle,
          loading: _pending == _Action.google,
          enabled: !_busy,
          onPressed: _signInWithGoogle,
        ).animate().fadeIn(
          delay: 220.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
        const SizedBox(height: AppSpacing.md),
        AuthFooterPrompt(
          prompt: l10n.haveAccountPrompt,
          action: l10n.haveAccountAction,
          onPressed: _busy ? null : _back,
        ).animate().fadeIn(
          delay: 260.ms,
          duration: 300.ms,
          curve: AppCurves.standard,
        ),
      ],
    );
  }
}

enum _Action { email, google }
