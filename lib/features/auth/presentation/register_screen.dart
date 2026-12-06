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
import 'package:flutter/services.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_buttons.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';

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
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmFocus = FocusNode();

  bool _submitted = false;
  bool _obscure = true;
  _Action? _pending;

  Timer? _usernameTimer;
  bool? _usernameAvailable;
  bool _checkingUsername = false;
  int _takenCount = 0;
  List<String> _suggestions = const <String>[];
  String? _usernameReason;

  bool get _busy => _pending != null;

  @override
  void dispose() {
    _usernameTimer?.cancel();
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

  void _onUsernameChanged(String value) {
    _usernameTimer?.cancel();
    final String text = normalizeUsername(value);
    final String? reason = usernameInvalidReason(text);
    if (text.isEmpty) {
      setState(() {
        _usernameAvailable = null;
        _usernameReason = null;
        _suggestions = const <String>[];
      });
      return;
    }
    if (reason != null) {
      setState(() {
        _usernameAvailable = false;
        _usernameReason = reason;
        _suggestions = const <String>[];
      });
      return;
    }
    setState(() {
      _checkingUsername = true;
      _usernameAvailable = null;
      _usernameReason = null;
    });
    _usernameTimer = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted) return;
      try {
        final bool available = await ref
            .read(authControllerProvider.notifier)
            .checkUsernameAvailable(text);
        if (!mounted) return;
        setState(() {
          _checkingUsername = false;
          _usernameAvailable = available;
          if (!available) {
            _takenCount++;
            if (_takenCount >= 2) {
              _suggestions = suggestUsernames(text, _displayName.text.trim());
            }
          } else {
            _suggestions = const <String>[];
          }
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _checkingUsername = false);
      }
    });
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
              AuthTextField(
                controller: _username,
                focusNode: _usernameFocus,
                label: l10n.labelUsername,
                icon: PhosphorIconsRegular.at,
                prefixText: '@',
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.username],
                enabled: !_busy,
                nextFocus: _emailFocus,
                inputFormatters: <TextInputFormatter>[
                  TextInputFormatter.withFunction(
                    (TextEditingValue oldValue, TextEditingValue newValue) =>
                        newValue.copyWith(
                          text: formatUsernameInput(newValue.text),
                          selection: TextSelection.collapsed(
                            offset: formatUsernameInput(newValue.text).length,
                          ),
                        ),
                  ),
                ],
                onChanged: _onUsernameChanged,
                validator: (String? value) => validateUsername(l10n, value),
              ),
              if (_checkingUsername ||
                  _usernameAvailable != null ||
                  _usernameReason != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.xs,
                    bottom: AppSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      if (_checkingUsername)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else if (_usernameAvailable == true)
                        Icon(
                          PhosphorIconsRegular.check,
                          size: 14,
                          color: theme.colorScheme.primary,
                        )
                      else
                        Icon(
                          PhosphorIconsRegular.x,
                          size: 14,
                          color: theme.colorScheme.error,
                        ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _checkingUsername
                              ? l10n.usernameChecking
                              : (_usernameAvailable == true
                                    ? l10n.usernameAvailable
                                    : (_usernameReason != null
                                          ? usernameReasonMessage(
                                              l10n,
                                              _usernameReason!,
                                            )
                                          : l10n.usernameTaken)),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _usernameAvailable == true
                                ? theme.colorScheme.primary
                                : theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_suggestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.xs,
                    bottom: AppSpacing.sm,
                  ),
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    children: <Widget>[
                      for (final String s in _suggestions)
                        ActionChip(
                          label: Text(s),
                          onPressed: () {
                            _username.text = s;
                            _onUsernameChanged(s);
                          },
                        ),
                    ],
                  ),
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
          onPressed: _busy ? null : _register,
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
