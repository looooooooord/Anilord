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
import 'package:anilord/features/auth/presentation/widgets/auth_buttons.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final FocusNode _emailFocus = FocusNode();

  bool _submitted = false;
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _submitted = true);
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .sendPasswordReset(_email.text.trim());
      if (!mounted) return;
      setState(() => _sent = true);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      final AppLocalizations l10n = AppLocalizations.of(context);
      showAuthMessage(context, authFailureMessage(
            l10n,
            failure,
            numbers: appNumbersOf(context),
          ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
        AnimatedSwitcher(
          duration: AppDurations.normal,
          switchInCurve: AppCurves.standard,
          switchOutCurve: AppCurves.standard,
          child: _sent
              ? _SentState(
                  key: const ValueKey<String>('sent'),
                  message: l10n.resetSent,
                  button: l10n.backToSignIn,
                  onPressed: _back,
                )
              : _form(l10n, theme),
        ),
      ],
    );
  }

  Widget _form(AppLocalizations l10n, ThemeData theme) {
    return Column(
      key: const ValueKey<String>('form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.forgotTitle,
          style: theme.textTheme.headlineMedium,
        ).animate().fadeIn(
              duration: 320.ms,
              curve: AppCurves.standard,
            ),
        const SizedBox(height: AppSpacing.xxl),
        Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.always
              : AutovalidateMode.disabled,
          child: AuthTextField(
            controller: _email,
            focusNode: _emailFocus,
            label: l10n.labelEmail,
            icon: PhosphorIconsRegular.envelopeSimple,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.email],
            enabled: !_busy,
            onFieldSubmitted: (_) => _send(),
            validator: (String? value) => validateEmail(l10n, value),
          ),
        ).animate().fadeIn(
              delay: 80.ms,
              duration: 300.ms,
              curve: AppCurves.standard,
            ),
        const SizedBox(height: AppSpacing.xl),
        AuthPrimaryButton(
          label: l10n.sendResetAction,
          loading: _busy,
          onPressed: _busy ? null : _send,
        ).animate().fadeIn(
              delay: 140.ms,
              duration: 300.ms,
              curve: AppCurves.standard,
            ),
      ],
    );
  }
}

class _SentState extends StatelessWidget {
  const _SentState({
    required this.message,
    required this.button,
    required this.onPressed,
    super.key,
  });

  final String message;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          PhosphorIconsRegular.checkCircle,
          size: 44,
          color: scheme.primary,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.xxl),
        AuthPrimaryButton(label: button, onPressed: onPressed),
      ],
    ).animate().fadeIn(
          duration: 300.ms,
          curve: AppCurves.standard,
        );
  }
}
