import 'dart:async';
import 'dart:convert';

import 'package:anilord/core/constants/countries.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_avatar.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:anilord/features/auth/presentation/widgets/birth_date_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/country_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/profile_photo.dart';
import 'package:anilord/features/auth/presentation/widgets/username_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The single floating step-by-step profile completion sheet used after Google
/// sign-in and whenever an incomplete account starts the app.
class ProfileCompletionSheet extends ConsumerStatefulWidget {
  const ProfileCompletionSheet({super.key, this.onCompleted});

  final VoidCallback? onCompleted;

  @override
  ConsumerState<ProfileCompletionSheet> createState() =>
      _ProfileCompletionSheetState();
}

class _ProfileCompletionSheetState
    extends ConsumerState<ProfileCompletionSheet> {
  static const int _stepCount = 4;
  static const int _usernameStep = 0;
  static const int _nameStep = 1;
  static const int _birthStep = 2;
  static const int _countryStep = 3;

  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final FocusNode _usernameFocus = FocusNode();
  final FocusNode _nameFocus = FocusNode();
  final GlobalKey<UsernameFieldState> _usernameKey =
      GlobalKey<UsernameFieldState>();

  late SharedPreferences _prefs;
  String _uid = '';
  int _step = _usernameStep;
  bool _forward = true;
  bool _submitting = false;
  bool _suggesting = false;
  String _initialUsername = '';
  String _usernameAvailable = '';
  String? _avatarUrl;
  DateTime? _birthDate;
  String? _countryCode;
  String? _error;
  bool _errorRetryable = false;

  String get _draftKey => 'auth.completionDraft.$_uid';

  @override
  void initState() {
    super.initState();
    _prefs = ref.read(sharedPreferencesProvider);
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    if (user != null && !user.isGuest) {
      _uid = user.id;
      _nameCtrl.text = user.displayName;
      _usernameCtrl.text = user.username ?? '';
      _initialUsername = _usernameCtrl.text;
      _avatarUrl = user.avatarUrl;
      _restoreDraft();
      if (_usernameCtrl.text.isEmpty) unawaited(_prefillUsername(user));
    }
    _usernameCtrl.addListener(_onFieldChanged);
    _nameCtrl.addListener(_onNameChanged);
    if (_step == _usernameStep) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _usernameCtrl.text.isNotEmpty) {
          _usernameFocus.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _usernameCtrl.removeListener(_onFieldChanged);
    _nameCtrl.removeListener(_onNameChanged);
    _usernameCtrl.dispose();
    _nameCtrl.dispose();
    _usernameFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _restoreDraft() {
    final String? raw = _prefs.getString(_draftKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final Map<String, Object?> data = decoded.cast<String, Object?>();
      final Object? username = data['username'];
      if (username is String && username.isNotEmpty) {
        _usernameCtrl.text = normalizeUsername(username);
        _initialUsername = _usernameCtrl.text;
        _usernameCtrl.selection = TextSelection.collapsed(
          offset: _usernameCtrl.text.length,
        );
      }
      final Object? displayName = data['displayName'];
      if (displayName is String && displayName.isNotEmpty) {
        _nameCtrl.text = displayName;
        _nameCtrl.selection = TextSelection.collapsed(
          offset: _nameCtrl.text.length,
        );
      }
      final Object? birth = data['birthDate'];
      if (birth is String) _birthDate = DateTime.tryParse(birth);
      final Object? country = data['countryCode'];
      if (country is String && country.isNotEmpty) _countryCode = country;
      final Object? avatar = data['avatarUrl'];
      if (avatar is String && avatar.isNotEmpty) _avatarUrl = avatar;
      final Object? step = data['step'];
      if (step is num) _step = step.toInt().clamp(0, _stepCount - 1);
    } catch (_) {
      // A damaged draft simply starts from the beginning.
    }
  }

  void _persistDraft() {
    if (_uid.isEmpty) return;
    unawaited(
      _prefs.setString(
        _draftKey,
        jsonEncode(<String, Object?>{
          'username': _usernameCtrl.text.trim(),
          'displayName': _nameCtrl.text,
          'birthDate': _birthDate?.toIso8601String(),
          'countryCode': _countryCode,
          'avatarUrl': _avatarUrl,
          'step': _step,
        }),
      ),
    );
  }

  void _clearDraft() {
    if (_uid.isEmpty) return;
    unawaited(_prefs.remove(_draftKey));
  }

  Future<void> _prefillUsername(AppUser user) async {
    if (_suggesting) return;
    _suggesting = true;
    final String hint = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : ((user.email ?? '').split('@').first);
    final List<String> candidates = suggestUsernames('', hint);
    try {
      for (final String candidate in candidates) {
        final bool ok = await ref
            .read(authControllerProvider.notifier)
            .checkUsernameAvailable(candidate);
        if (!mounted) return;
        if (ok && _usernameCtrl.text.trim().isEmpty) {
          _usernameCtrl.text = candidate;
          _initialUsername = candidate;
          _usernameCtrl.selection = TextSelection.collapsed(
            offset: candidate.length,
          );
          setState(() {});
          _persistDraft();
          return;
        }
      }
    } catch (_) {
      // Offline: the field still lets the user type a handle.
    } finally {
      _suggesting = false;
    }
  }

  void _onFieldChanged() {
    _persistDraft();
  }

  void _onNameChanged() {
    _persistDraft();
    if (mounted) setState(() {});
  }

  DateTime? _computedBirthDate() => _birthDate;

  bool _tooYoung() {
    final DateTime? date = _computedBirthDate();
    if (date == null) return false;
    return !isOldEnough(ageFromBirthDate(date));
  }

  bool _valid(AppLocalizations l10n) {
    switch (_step) {
      case _usernameStep:
        final String typed = normalizeUsername(_usernameCtrl.text);
        return isValidUsername(typed) &&
            _usernameAvailable.isNotEmpty &&
            _usernameAvailable == typed;
      case _nameStep:
        return validateDisplayName(l10n, _nameCtrl.text) == null;
      case _birthStep:
        return _computedBirthDate() != null && !_tooYoung();
      case _countryStep:
      default:
        return _countryCode != null &&
            kAppCountries.any((AppCountry c) => c.code == _countryCode);
    }
  }

  void _goTo(int step) {
    setState(() {
      _forward = step > _step;
      _step = step.clamp(0, _stepCount - 1);
      _error = null;
    });
    _persistDraft();
  }

  void _retry() {
    if (_submitting) return;
    if (_step == _countryStep) {
      unawaited(_submit());
    } else {
      _next();
    }
  }

  void _next() {
    if (_submitting) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (!_valid(l10n)) return;
    if (_step < _countryStep) {
      _goTo(_step + 1);
    } else {
      unawaited(_submit());
    }
  }

  void _back() {
    if (_submitting) return;
    if (_step > _usernameStep) {
      _goTo(_step - 1);
    } else {
      unawaited(_confirmSignOut());
    }
  }

  Future<void> _confirmSignOut() async {
    if (_submitting) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.completionSignOutConfirmTitle,
      message: l10n.completionSignOutConfirmBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.signOutAction,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    _clearDraft();
    await ref.read(authControllerProvider.notifier).signOut();
  }

  Future<void> _pickPhoto() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      final String? data = await pickProfilePhoto(context, l10n: l10n);
      if (data == null || !mounted) return;
      setState(() => _avatarUrl = data);
      _persistDraft();
    } on PhotoTooLargeException {
      if (mounted) setState(() => _error = l10n.photoTooLarge);
    } on Object {
      if (mounted) setState(() => _error = l10n.avatarPickFailed);
    }
  }

  Future<void> _pickBirth() async {
    final DateTime? chosen = await pickBirthDate(
      context,
      current: _birthDate,
      title: AppLocalizations.of(context).completionBirthTitle,
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _birthDate = chosen;
      _error = null;
    });
    _persistDraft();
  }

  Future<void> _pickCountry() async {
    final AppCountry? country = await pickCountry(
      context,
      current: _countryCode,
    );
    if (country == null || !mounted) return;
    setState(() {
      _countryCode = country.code;
      _error = null;
    });
    _persistDraft();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DateTime? birth = _computedBirthDate();
    final String? country = _countryCode;
    final String username = normalizeUsername(_usernameCtrl.text);
    final String displayName = _nameCtrl.text.trim();
    if (birth == null || country == null) return;
    setState(() {
      _submitting = true;
      _error = null;
      _errorRetryable = false;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .completeProfile(
            username: username,
            displayName: displayName,
            birthDate: birth,
            countryCode: country,
            avatarUrl:
                _avatarUrl != null && _avatarUrl!.startsWith('data:image')
                ? _avatarUrl
                : null,
          );
      _clearDraft();
      if (!mounted) return;
      widget.onCompleted?.call();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      final String message = authFailureMessage(
        l10n,
        failure,
        numbers: appNumbersOf(context),
      );
      if (failure is AuthUsernameTakenFailure) {
        await _prefs.remove(_draftKey);
        if (!mounted) return;
        setState(() {
          _step = _usernameStep;
          _forward = false;
          _usernameAvailable = '';
          _error = message.isEmpty ? l10n.authErrorUsernameTaken : message;
          _errorRetryable = false;
        });
        _persistDraft();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _usernameKey.currentState?.markTaken();
          }
        });
      } else {
        // A transient failure never moves the user back a step; the retry
        // action stays on the current step.
        setState(() {
          _error = message;
          _errorRetryable = failure.isTransient;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = l10n.authErrorUnknown;
          _errorRetryable = false;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser? user = ref.watch(authControllerProvider).asData?.value;
    final bool valid = _valid(l10n);
    final String title = switch (_step) {
      _usernameStep => l10n.completionUsernameTitle,
      _nameStep => l10n.completionDisplayTitle,
      _birthStep => l10n.completionBirthTitle,
      _countryStep => l10n.completionCountryTitle,
      _ => l10n.completeProfileTitle,
    };

    final Widget step = KeyedSubtree(
      key: ValueKey<int>(_step),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          switch (_step) {
            _usernameStep => UsernameField(
              key: _usernameKey,
              controller: _usernameCtrl,
              focusNode: _usernameFocus,
              initialUsername: _initialUsername,
              displayNameHint: _nameCtrl.text.trim().isNotEmpty
                  ? _nameCtrl.text.trim()
                  : (user?.displayName ?? ''),
              enabled: !_submitting,
              autofocus: true,
              textInputAction: TextInputAction.next,
              nextFocus: _nameFocus,
              label: l10n.labelUsername,
              onFieldSubmitted: (_) => _next(),
              onStatusChanged: (String available) {
                if (available == _usernameAvailable) return;
                _usernameAvailable = available;
                if (mounted) setState(() {});
              },
            ),
            _nameStep => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AuthTextField(
                  controller: _nameCtrl,
                  focusNode: _nameFocus,
                  label: l10n.labelDisplayName,
                  icon: AppIcons.user,
                  textInputAction: TextInputAction.next,
                  autofillHints: const <String>[AutofillHints.name],
                  autofocus: true,
                  enabled: !_submitting,
                  onFieldSubmitted: (_) => _next(),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: <Widget>[
                    AppAvatar(
                      avatarUrl: _avatarUrl,
                      displayName: _nameCtrl.text,
                      size: 56,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _submitting ? null : _pickPhoto,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadii.pillShape,
                          ),
                        ),
                        icon: const Icon(AppIcons.imageSquare, size: 18),
                        label: Text(
                          l10n.completionPhotoChange,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_avatarUrl != null)
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () {
                                setState(() => _avatarUrl = null);
                                _persistDraft();
                              },
                        tooltip: l10n.completionPhotoRemove,
                        icon: const Icon(AppIcons.trash, size: 18),
                      ),
                  ],
                ),
              ],
            ),
            _birthStep => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _pickBirth,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    alignment: AlignmentDirectional.centerStart,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.largeShape,
                    ),
                  ),
                  icon: const Icon(AppIcons.calendarBlank, size: 20),
                  label: Text(
                    _birthDate == null
                        ? l10n.birthDateChoose
                        : formatBirthDate(l10n, _birthDate!),
                  ),
                ),
                if (_birthDate != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Text(
                      _tooYoung()
                          ? l10n.authErrorAgeRestricted
                          : l10n.ageYears(ageFromBirthDate(_birthDate!)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _tooYoung()
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            _countryStep => Builder(
              builder: (BuildContext context) {
                final AppCountry? country = countryByCode(_countryCode);
                final bool arabic =
                    Localizations.localeOf(context).languageCode == 'ar';
                return OutlinedButton.icon(
                  onPressed: _submitting ? null : _pickCountry,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 56),
                    alignment: AlignmentDirectional.centerStart,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.largeShape,
                    ),
                  ),
                  icon: const Icon(AppIcons.globe, size: 20),
                  label: Text(
                    country == null
                        ? l10n.labelCountry
                        : '${country.flag}  ${country.name(arabic)}',
                  ),
                );
              },
            ),
            _ => const SizedBox.shrink(),
          },
        ],
      ),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _back();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: _submitting ? null : _back,
                        tooltip: l10n.backLabel,
                        icon: Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? AppIcons.arrowRight
                              : AppIcons.arrowLeft,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          l10n.completeProfileTitle,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _submitting ? null : _confirmSignOut,
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.onSurfaceVariant,
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          textStyle: theme.textTheme.labelSmall,
                        ),
                        child: Text(l10n.signOutAction),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: AppRadii.pillShape,
                    child: LinearProgressIndicator(
                      value: (_step + 1) / _stepCount,
                      minHeight: 4,
                      backgroundColor: scheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      l10n.stepOf(_step + 1, _stepCount),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder:
                        (Widget child, Animation<double> animation) =>
                            CompletionSlideTransition(
                              forward: _forward,
                              step: _step,
                              animation: animation,
                              child: child,
                            ),
                    child: step,
                  ),
                ],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppSheets.surfaceColor(theme),
              border: Border(
                top: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.18),
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_error != null && _error!.isNotEmpty) ...<Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(
                          AppIcons.warningCircle,
                          size: 18,
                          color: scheme.error,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ),
                        if (_errorRetryable)
                          TextButton(
                            key: const ValueKey<String>('completion-retry'),
                            onPressed: _submitting ? null : _retry,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                              ),
                              textStyle: theme.textTheme.labelSmall,
                            ),
                            child: Text(l10n.retry),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  FilledButton(
                    onPressed: _submitting || !valid ? null : _next,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.pillShape,
                      ),
                      textStyle: theme.textTheme.labelLarge,
                    ),
                    child: _submitting
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.onPrimary,
                            ),
                          )
                        : Text(
                            _step == _countryStep
                                ? l10n.completionFinish
                                : l10n.completionContinue,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The slide offset of one completion step, mirrored for right-to-left text.
Offset completionStepSlideBegin({
  required bool forward,
  required bool incoming,
  required TextDirection direction,
}) {
  final double directionFactor = direction == TextDirection.rtl ? -1 : 1;
  final double distance = (forward ? 1 : -1) * (incoming ? 0.08 : -0.08);
  return Offset(distance * directionFactor, 0);
}

/// Applies the step transition in the current text direction.
class CompletionSlideTransition extends StatelessWidget {
  const CompletionSlideTransition({
    super.key,
    required this.child,
    required this.step,
    required this.forward,
    required this.animation,
  });

  final Widget child;
  final int step;
  final bool forward;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final bool incoming =
        (child.key as ValueKey<Object?>?)?.value == step;
    final Offset begin = completionStepSlideBegin(
      forward: forward,
      incoming: incoming,
      direction: Directionality.of(context),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(begin: begin, end: Offset.zero).animate(
          animation,
        ),
        child: child,
      ),
    );
  }
}
