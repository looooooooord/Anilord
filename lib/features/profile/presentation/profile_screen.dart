import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/constants/countries.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_avatar.dart';
import 'package:anilord/core/widgets/floating_nav_bar.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/profile/presentation/reauth_password_sheet.dart';
import 'package:anilord/features/profile/presentation/widgets/cooldown_countdown.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:anilord/features/auth/presentation/widgets/birth_date_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/country_picker.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/presentation/sync_status_tile.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:anilord/features/auth/presentation/widgets/profile_photo.dart';
import 'package:anilord/features/auth/presentation/widgets/username_field.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;
  bool _guestPromptChecked = false;

  AppUser get _user =>
      ref.read(authControllerProvider).asData?.value ?? const AppUser.guest();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeShowGuestSyncPrompt(),
    );
  }

  Future<void> _maybeShowGuestSyncPrompt() async {
    if (_guestPromptChecked || !mounted) return;
    _guestPromptChecked = true;
    final AppUser user = _user;
    if (!user.isGuest) return;
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getBool('guest.syncPromptShown') == true) return;
    await prefs.setBool('guest.syncPromptShown', true);
    if (!mounted) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(l10n.guestSyncPromptTitle),
        content: Text(l10n.guestSyncPromptBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.push(AppRoutes.register);
            },
            child: Text(l10n.registerAction),
          ),
        ],
      ),
    );
  }

  void _message(String text) {
    AppToast.show(context, text);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.settings);
    }
  }

  Future<void> _guard(
    Future<void> Function() action, {
    void Function(AuthFailure failure)? onFailure,
  }) async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } on AuthFailure catch (failure) {
      if (onFailure != null) {
        if (mounted) onFailure(failure);
        return;
      }
      if (mounted) {
        _message(
          authFailureMessage(
            l10n,
            failure,
            numbers: appNumbersOf(context),
          ),
        );
      }
    } on Object {
      if (mounted) _message(l10n.authErrorUnknown);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------- avatar

  Future<void> _openAvatarSheet() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _AvatarChoice? choice = await AppSheets.raw<_AvatarChoice>(
      context,
      builder: (BuildContext context) =>
          _AvatarSheet(hasPhoto: _user.avatarUrl != null, l10n: l10n),
    );
    if (choice == null || !mounted) return;
    if (choice.remove) {
      await _guard(() async {
        await ref
            .read(authControllerProvider.notifier)
            .updateProfile(
              displayName: _user.displayName,
              username: _user.username ?? '',
              clearAvatar: true,
            );
        if (mounted) _message(l10n.photoRemoved);
      });
      return;
    }
    await _pickPhoto();
  }

  Future<void> _pickPhoto() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String dataUrl;
    try {
      final String? picked = await pickProfilePhoto(context, l10n: l10n);
      if (picked == null || !mounted) return;
      dataUrl = picked;
    } on PhotoTooLargeException {
      if (mounted) _message(l10n.photoTooLarge);
      return;
    } on Object {
      if (mounted) _message(l10n.avatarPickFailed);
      return;
    }
    await _guard(() async {
      await ref
          .read(authControllerProvider.notifier)
          .updateProfile(
            displayName: _user.displayName,
            username: _user.username ?? '',
            avatarUrl: dataUrl,
          );
      if (mounted) _message(l10n.profileSaved);
    });
  }

  // --------------------------------------------------------------- sheets

  Future<void> _editDisplayName() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    // First value: no cooldown. Every later change waits 24 hours.
    final DateTime? lockedUntil =
        displayNameChangeAllowedAt(user.displayNameChangedAt);
    if (lockedUntil != null) {
      final bool unlocked = await _showCooldown(
        title: l10n.displayNameLabel,
        until: lockedUntil,
      );
      if (!unlocked || !mounted) return;
    }
    final String? next = await AppSheets.raw<String>(
      context,
      builder: (BuildContext context) =>
          _DisplayNameSheet(current: user.displayName),
    );
    if (next == null || !mounted || next.trim() == user.displayName) return;
    await _guard(
      () async {
        await ref.read(authControllerProvider.notifier).updateProfile(
              displayName: next,
              username: user.username ?? '',
              avatarUrl: user.avatarUrl,
            );
        if (mounted) _message(l10n.profileSaved);
      },
      onFailure: (AuthFailure failure) {
        if (failure is AuthDisplayNameCooldownFailure) {
          unawaited(
            _showCooldown(
              title: l10n.displayNameLabel,
              until: failure.nextAllowed,
            ),
          );
        } else {
          _message(
            authFailureMessage(
              l10n,
              failure,
              numbers: appNumbersOf(context),
            ),
          );
        }
      },
    );
  }

  Future<void> _editUsername() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    final DateTime? lockedUntil =
        usernameChangeAllowedAt(user.usernameChangedAt);
    if (lockedUntil != null) {
      final bool unlocked = await _showCooldown(
        title: l10n.usernameLabel,
        until: lockedUntil,
      );
      if (!unlocked || !mounted) return;
    }
    final String? next = await AppSheets.raw<String>(
      context,
      builder: (BuildContext context) => _UsernameSheet(user: user),
    );
    if (next == null ||
        !mounted ||
        normalizeUsername(next) == normalizeUsername(user.username ?? '')) {
      return;
    }
    await _guard(
      () async {
        await ref.read(authControllerProvider.notifier).updateProfile(
              displayName: user.displayName,
              username: next,
              avatarUrl: user.avatarUrl,
            );
        if (mounted) _message(l10n.profileSaved);
      },
      onFailure: (AuthFailure failure) {
        if (failure is AuthUsernameCooldownFailure) {
          unawaited(
            _showCooldown(
              title: l10n.usernameLabel,
              until: failure.nextAllowed,
            ),
          );
        } else {
          _message(
            authFailureMessage(
              l10n,
              failure,
              numbers: appNumbersOf(context),
            ),
          );
        }
      },
    );
  }

  /// The small locked sheet: field name, a lock, the live countdown, the date
  /// and one confirmation. When the countdown ends the sheet closes itself so
  /// the editor opens.
  Future<bool> _showCooldown({
    required String title,
    required DateTime until,
  }) async {
    final _CooldownDone? done = await AppSheets.raw<_CooldownDone>(
      context,
      builder: (BuildContext context) =>
          _CooldownSheet(title: title, until: until),
    );
    return done == _CooldownDone.edit;
  }

  Future<void> _editAge() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int? age = await AppSheets.raw<int>(
      context,
      builder: (BuildContext context) => _AgeSheet(
        current: _user.age,
        title: l10n.agePickerTitle,
        action: l10n.saveChanges,
      ),
    );
    if (age == null || !mounted) return;
    // The birth date behind this age is written once, so ask once.
    if (!await confirmPermanentProfileFields(context) || !mounted) return;
    await _guard(() async {
      await ref
          .read(authControllerProvider.notifier)
          .updateDetails(
            age: age,
            birthDate: birthDateFromAge(age),
            profileComplete: true,
          );
      if (mounted) _message(l10n.profileSaved);
    });
  }

  Future<void> _editCountry() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppCountry? country = await pickCountry(
      context,
      current: _user.countryCode,
    );
    if (country == null || !mounted) return;
    if (!await confirmPermanentProfileFields(context) || !mounted) return;
    await _guard(() async {
      await ref
          .read(authControllerProvider.notifier)
          .updateDetails(countryCode: country.code, profileComplete: true);
      if (mounted) _message(l10n.profileSaved);
    });
  }

  Future<void> _editPassword() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final _Passwords? result = await AppSheets.raw<_Passwords>(
      context,
      builder: (BuildContext context) => _PasswordSheet(l10n: l10n),
    );
    if (result == null || !mounted) return;
    await _guard(() async {
      await ref
          .read(authControllerProvider.notifier)
          .changePassword(
            currentPassword: result.current,
            newPassword: result.next,
          );
      if (mounted) _message(l10n.passwordUpdated);
    });
  }

  Future<void> _link(String provider) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (provider == 'email') {
      final String? password = await AppSheets.raw<String>(
        context,
        builder: (BuildContext context) => _EmailLinkSheet(l10n: l10n),
      );
      if (password == null || password.isEmpty || !mounted) return;
      await _guard(() async {
        await ref
            .read(authControllerProvider.notifier)
            .linkEmailPassword(password: password);
        if (mounted) _message(l10n.providerLinked);
      });
      return;
    }
    await _guard(() async {
      await ref.read(authControllerProvider.notifier).linkProvider(provider);
      if (mounted) _message(l10n.providerLinked);
    });
  }

  /// The new address goes through verify-before-update, so the account keeps
  /// its current address until the new one is verified.
  Future<void> _changeEmail() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? email = await AppSheets.raw<String>(
      context,
      builder: (BuildContext context) => _EmailChangeSheet(l10n: l10n),
    );
    if (email == null || !mounted) return;
    await _guard(() async {
      await ref
          .read(authControllerProvider.notifier)
          .verifyBeforeUpdateEmail(email);
      if (mounted) _message(l10n.emailVerificationChangeSent);
    });
  }

  Future<void> _setSync(bool value) async {
    await _guard(
      () => ref
          .read(authControllerProvider.notifier)
          .updateDetails(syncEnabled: value),
    );
  }

  Future<void> _chooseLanguage(String code) async {
    await ref.read(localeControllerProvider.notifier).select(Locale(code));
    // The account's preferred language follows the interface language.
    await _guard(
      () => ref
          .read(authControllerProvider.notifier)
          .updateDetails(preferredLanguage: code),
    );
  }

  Future<void> _signOut() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Work that is still waiting in the outbox is lost with the account; say
    // so before the confirmation instead of after.
    final bool unsynced = ref.read(syncServiceProvider).hasPendingWrites;
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.signOutTitle,
      message: unsynced ? l10n.signOutUnsyncedBody : l10n.signOutBody,
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.signOutAction,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    final bool? confirmed = await AppSheets.raw<bool>(
      context,
      builder: (BuildContext context) =>
          _DeleteDialog(l10n: l10n, username: user.username ?? ''),
    );
    if (confirmed != true || !mounted) return;

    // Re-authentication: password for email accounts, Google for Google accounts.
    if (user.hasProvider('email') && !user.hasProvider('google')) {
      final String? password = await AppSheets.raw<String>(
        context,
        builder: (BuildContext context) => ReauthPasswordSheet(l10n: l10n),
      );
      if (password == null || password.isEmpty || !mounted) return;
      try {
        await ref
            .read(authControllerProvider.notifier)
            .reauthenticate(password: password);
      } catch (_) {
        _message(l10n.authErrorUnknown);
        return;
      }
    } else if (user.hasProvider('google')) {
      try {
        await ref
            .read(authControllerProvider.notifier)
            .reauthenticate(google: true);
      } catch (_) {
        _message(l10n.authErrorUnknown);
        return;
      }
    }

    if (!mounted) return;
    // A blocking progress dialog: the account, its data and the handle are
    // removed in a batch, and the dialog stays until it finishes.
    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _DeleteProgressDialog(
        l10n: l10n,
        action: () => ref.read(authControllerProvider.notifier).deleteAccount(),
        onDeleted: () => _message(l10n.accountDeleted),
        onFailed: (String message) => _message(message),
      ),
    );
  }

  // ----------------------------------------------------------------- view

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user =
        ref.watch(authControllerProvider).asData?.value ??
        const AppUser.guest();
    final String language = ref.watch(localeControllerProvider).languageCode;
    final AppCountry? country = countryByCode(user.countryCode);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 64,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
          child: IconButton(
            onPressed: _back,
            tooltip: l10n.backLabel,
            icon: Icon(
              Directionality.of(context) == TextDirection.rtl
                  ? PhosphorIconsRegular.arrowRight
                  : PhosphorIconsRegular.arrowLeft,
            ),
          ),
        ),
        title: Text(l10n.profileTitle),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            FloatingNavBar.reservedHeight(context) + AppSpacing.xl,
          ),
          children: <Widget>[
            _header(user, l10n, scheme),
            if (!user.isGuest) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              SettingsSection(
                title: l10n.accountInfoSection,
                children: <Widget>[
                  SettingsRow(
                    icon: PhosphorIconsRegular.identificationBadge,
                    title: l10n.displayNameLabel,
                    value: user.displayName,
                    onTap: _busy ? null : _editDisplayName,
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.at,
                    title: l10n.usernameLabel,
                    value: user.username == null ? null : '@${user.username}',
                    onTap: _busy ? null : _editUsername,
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.envelopeSimple,
                    title: l10n.emailLabel,
                    value: user.email ?? l10n.notSet,
                    onTap: user.hasProvider('email') && !_busy
                        ? _changeEmail
                        : null,
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.calendarBlank,
                    title: l10n.ageLabel,
                    value: user.age == null
                        ? l10n.notSet
                        : l10n.ageYears(user.age!),
                    trailing: user.age == null ? null : const LockedValueIcon(),
                    onTap: _busy
                        ? null
                        : user.age == null
                        ? _editAge
                        : () => _message(l10n.birthDateLockedToast),
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.globe,
                    title: l10n.countryLabel,
                    value: country == null
                        ? l10n.notSet
                        : '${country.flag}  ${country.name(language == 'ar')}',
                    trailing: user.countryCode == null
                        ? null
                        : const LockedValueIcon(),
                    onTap: _busy
                        ? null
                        : user.countryCode == null
                        ? _editCountry
                        : () => _message(l10n.countryLockedToast),
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.translate,
                    title: l10n.appLanguageLabel,
                    value: language == 'ar'
                        ? l10n.languageArabic
                        : l10n.languageEnglish,
                    onTap: () =>
                        _chooseLanguage(language == 'ar' ? 'en' : 'ar'),
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.clockCounterClockwise,
                    title: l10n.joinedLabel,
                    value: user.joinedAt == null
                        ? l10n.notSet
                        : MaterialLocalizations.of(context)
                              .formatShortDate(user.joinedAt!.toLocal()),
                  ),
                ],
              ),
              SettingsSection(
                title: l10n.accountSettingsSection,
                children: <Widget>[
                  SettingsRow(
                    icon: PhosphorIconsRegular.lockSimple,
                    title: l10n.changePasswordTitle,
                    onTap: _busy ? null : _editPassword,
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.linkSimple,
                    title: l10n.linkingTitle,
                    footer: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _linkedRow(
                          l10n.googleProviderLabel,
                          user.hasProvider('google'),
                          l10n,
                          scheme,
                        ),
                        _linkedRow(
                          l10n.emailProviderLabel,
                          user.hasProvider('email'),
                          l10n,
                          scheme,
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<SyncStatus>(
                    valueListenable: ref.read(syncServiceProvider).status,
                    builder:
                        (
                          BuildContext context,
                          SyncStatus status,
                          Widget? child,
                        ) => SettingsSwitchRow(
                          icon: PhosphorIconsRegular.arrowsClockwise,
                          title: l10n.syncLabel,
                          subtitle: syncStatusText(l10n, user, status),
                          value: user.syncEnabled,
                          enabled: !_busy,
                          onChanged: _setSync,
                        ),
                  ),
                  const SyncStatusTile(),
                  SettingsRow(
                    icon: PhosphorIconsRegular.devices,
                    title: l10n.devicesTitle,
                    onTap: () => context.push(AppRoutes.devices),
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.signOut,
                    title: l10n.signOutAction,
                    destructive: true,
                    onTap: _busy ? null : _signOut,
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.trash,
                    title: l10n.deleteAccountAction,
                    destructive: true,
                    onTap: _busy ? null : _deleteAccount,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _linkedRow(
    String label,
    bool linked,
    AppLocalizations l10n,
    ColorScheme scheme,
  ) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (linked)
            Row(
              children: <Widget>[
                Icon(
                  PhosphorIconsFill.checkCircle,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Text(
                  l10n.linkedStatus,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          else
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _link(
                      label == l10n.googleProviderLabel ? 'google' : 'email',
                    ),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                textStyle: theme.textTheme.labelSmall,
              ),
              child: Text(l10n.linkAction),
            ),
        ],
      ),
    );
  }

  Widget _header(AppUser user, AppLocalizations l10n, ColorScheme scheme) {
    final ThemeData theme = Theme.of(context);
    final bool guest = user.isGuest;
    final String displayName = guest ? l10n.guestName : user.displayName;

    return Column(
      children: <Widget>[
        Center(
          child: Semantics(
            label: l10n.profilePhoto,
            button: !guest,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Hero(
                  tag: 'profile-avatar',
                  child: AppAvatar(
                    avatarUrl: user.avatarUrl,
                    displayName: user.displayName,
                    size: 110,
                  ),
                ),
                if (!guest)
                  PositionedDirectional(
                    end: 2,
                    bottom: 2,
                    child: Material(
                      color: scheme.surfaceContainerHighest,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: _busy ? null : _openAvatarSheet,
                        customBorder: const CircleBorder(),
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: Icon(
                            PhosphorIconsRegular.camera,
                            size: 17,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (!guest && user.username != null) ...<Widget>[
          Text(
            '@${user.username}',
            textDirection: TextDirection.ltr,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Text(
          displayName.isEmpty ? l10n.guestName : displayName,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (guest) ...<Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(
              top: AppSpacing.sm,
              start: AppSpacing.xl,
              end: AppSpacing.xl,
            ),
            child: Text(
              l10n.guestProfileBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.push(AppRoutes.register),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                    textStyle: theme.textTheme.labelLarge,
                  ),
                  child: Text(l10n.registerAction),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton(
                  onPressed: () => context.push(AppRoutes.signIn),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                    textStyle: theme.textTheme.labelLarge,
                  ),
                  child: Text(l10n.signInAction),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The sheet's answer for the avatar: pick a new photo or remove the current.
class _AvatarChoice {
  const _AvatarChoice.pick() : remove = false;
  const _AvatarChoice.remove() : remove = true;

  final bool remove;
}

class _AvatarSheet extends StatelessWidget {
  const _AvatarSheet({required this.hasPhoto, required this.l10n});

  final bool hasPhoto;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    Widget tile(IconData icon, String label, VoidCallback onTap) => ListTile(
      onTap: onTap,
      leading: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadii.small),
        ),
        child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
      ),
      title: Text(label, style: theme.textTheme.bodyLarge),
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 32,
            height: 4,
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            decoration: BoxDecoration(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
              borderRadius: AppRadii.pillShape,
            ),
          ),
          tile(
            PhosphorIconsRegular.imageSquare,
            l10n.chooseFromGallery,
            () => Navigator.of(context).pop(const _AvatarChoice.pick()),
          ),
          if (hasPhoto)
            tile(
              PhosphorIconsRegular.trash,
              l10n.removePhoto,
              () => Navigator.of(context).pop(const _AvatarChoice.remove()),
            ),
        ],
      ),
    );
  }
}

/// The display name alone: its own small floating editor.
class _DisplayNameSheet extends StatefulWidget {
  const _DisplayNameSheet({required this.current});

  final String current;

  @override
  State<_DisplayNameSheet> createState() => _DisplayNameSheetState();
}

class _DisplayNameSheetState extends State<_DisplayNameSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.of(context).pop(_name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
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
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.displayNameLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthTextField(
                controller: _name,
                label: l10n.displayNameLabel,
                icon: PhosphorIconsRegular.user,
                textInputAction: TextInputAction.done,
                autofillHints: const <String>[AutofillHints.name],
                validator: (String? value) => validateDisplayName(l10n, value),
                onChanged: (_) => setState(() {}),
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(l10n.saveChanges),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The handle alone: its own small floating editor, with the same live
/// availability line used everywhere else.
class _UsernameSheet extends ConsumerStatefulWidget {
  const _UsernameSheet({required this.user});

  final AppUser user;

  @override
  ConsumerState<_UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends ConsumerState<_UsernameSheet> {
  late final TextEditingController _username = TextEditingController(
    text: widget.user.username ?? '',
  );
  late bool _usernameOk = (widget.user.username ?? '').isNotEmpty;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _save() {
    final String value = normalizeUsername(_username.text);
    if (!_usernameOk || value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.usernameLabel,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            UsernameField(
              controller: _username,
              initialUsername: widget.user.username,
              label: l10n.usernameLabel,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _save(),
              onStatusChanged: (String available) {
                if (available.isNotEmpty != _usernameOk) {
                  setState(() => _usernameOk = available.isNotEmpty);
                }
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: _usernameOk ? _save : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
                textStyle: theme.textTheme.labelLarge,
              ),
              child: Text(l10n.saveChanges),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the cooldown sheet answered.
enum _CooldownDone { edit }

/// The locked field: name, a lock, the live countdown, the next date, and one
/// confirmation. At zero it closes itself so the editor opens.
class _CooldownSheet extends StatelessWidget {
  const _CooldownSheet({required this.title, required this.until});

  final String title;
  final DateTime until;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final MaterialLocalizations material = MaterialLocalizations.of(context);
    final DateTime local = until.toLocal();
    final String next = material.formatMediumDate(local);
    final String time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Icon(
            PhosphorIconsRegular.lockSimple,
            size: 22,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          CooldownCountdown(
            until: until,
            onUnlocked: () => Navigator.of(context).pop(_CooldownDone.edit),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.cooldownNextDate('$next · $time'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(l10n.okay),
          ),
        ],
      ),
    );
  }
}

class _AgeSheet extends StatefulWidget {
  const _AgeSheet({
    required this.current,
    required this.title,
    required this.action,
  });

  final int? current;
  final String title;
  final String action;

  @override
  State<_AgeSheet> createState() => _AgeSheetState();
}

class _AgeSheetState extends State<_AgeSheet> {
  late int _selected = widget.current ?? 20;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: AppRadii.pillShape,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 180,
            child: ListWheelScrollView.useDelegate(
              itemExtent: 40,
              diameterRatio: 1.6,
              perspective: 0.004,
              physics: const FixedExtentScrollPhysics(),
              controller: FixedExtentScrollController(
                initialItem: _selected - 13,
              ),
              onSelectedItemChanged: (int index) =>
                  setState(() => _selected = 13 + index),
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: 88,
                builder: (BuildContext context, int index) => Center(
                  child: Text(
                    '${13 + index}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: 13 + index == _selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: 13 + index == _selected
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_selected),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(widget.action),
          ),
        ],
      ),
    );
  }
}

class _Passwords {
  const _Passwords(this.current, this.next);

  final String current;
  final String next;
}

class _PasswordSheet extends ConsumerStatefulWidget {
  const _PasswordSheet({required this.l10n});

  final AppLocalizations l10n;

  @override
  ConsumerState<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends ConsumerState<_PasswordSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final FocusNode _nextFocus = FocusNode();
  final FocusNode _confirmFocus = FocusNode();
  bool _showCurrent = false;
  bool _showNext = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    _nextFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _save() {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(_Passwords(_current.text, _next.text));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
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
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: AppRadii.pillShape,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.changePasswordTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthTextField(
                controller: _current,
                label: l10n.currentPasswordLabel,
                icon: PhosphorIconsRegular.lockSimple,
                obscureText: !_showCurrent,
                onToggleVisibility: () =>
                    setState(() => _showCurrent = !_showCurrent),
                visibilityLabel: l10n.passwordVisibility,
                textInputAction: TextInputAction.next,
                nextFocus: _nextFocus,
                validator: (String? value) => validatePassword(l10n, value),
              ),
              const SizedBox(height: AppSpacing.md),
              AuthTextField(
                controller: _next,
                focusNode: _nextFocus,
                label: l10n.newPasswordLabel,
                icon: PhosphorIconsRegular.lock,
                obscureText: !_showNext,
                onToggleVisibility: () =>
                    setState(() => _showNext = !_showNext),
                visibilityLabel: l10n.passwordVisibility,
                textInputAction: TextInputAction.next,
                nextFocus: _confirmFocus,
                validator: (String? value) => validatePassword(l10n, value),
              ),
              const SizedBox(height: AppSpacing.md),
              AuthTextField(
                controller: _confirm,
                focusNode: _confirmFocus,
                label: l10n.confirmPasswordLabel,
                icon: PhosphorIconsRegular.lock,
                obscureText: !_showNext,
                textInputAction: TextInputAction.done,
                validator: (String? value) =>
                    validateConfirmPassword(l10n, value, password: _next.text),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(l10n.saveChanges),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.l10n, required this.username});

  final AppLocalizations l10n;
  final String username;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final TextEditingController _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  bool get _matches =>
      _word.text.trim().toLowerCase() == widget.username.trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = widget.l10n;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.deleteAccountTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.deleteAccountBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _word,
            onChanged: (_) => setState(() {}),
            style: theme.textTheme.bodyLarge,
            cursorColor: scheme.primary,
            decoration: InputDecoration(
              labelText: l10n.deleteAccountFieldLabel,
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.5 : 0.55,
              ),
              border: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide(color: scheme.primary, width: 1.4),
              ),
            ),
          ),
          if (_word.text.trim().isNotEmpty && !_matches)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: AppSpacing.xs),
              child: Text(
                l10n.deleteAccountMismatch,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  minimumSize: const Size(0, 42),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(l10n.cancel),
              ),
              const SizedBox(width: AppSpacing.xs),
              FilledButton(
                onPressed: _matches
                    ? () => Navigator.of(context).pop(true)
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                  minimumSize: const Size(0, 42),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: Text(l10n.deleteAccountAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The line under the sync switch: what the sync is doing right now.
String syncStatusText(AppLocalizations l10n, AppUser user, SyncStatus status) {
  if (!user.syncEnabled) return l10n.syncStatusOff;
  switch (status) {
    case SyncStatus.off:
      return l10n.syncStatusOff;
    case SyncStatus.syncing:
      return l10n.syncStatusSyncing;
    case SyncStatus.synced:
      return l10n.syncStatusSynced;
    case SyncStatus.offline:
      return l10n.syncStatusOffline;
    case SyncStatus.error:
      return l10n.syncStatusError;
  }
}

/// Asks for a password before adding it to a Google account.
class _EmailLinkSheet extends StatefulWidget {
  const _EmailLinkSheet({required this.l10n});

  final AppLocalizations l10n;

  @override
  State<_EmailLinkSheet> createState() => _EmailLinkSheetState();
}

class _EmailLinkSheetState extends State<_EmailLinkSheet> {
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
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = widget.l10n;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.emailProviderLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.linkEmailBody,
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
                autofillHints: const <String>[AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                visibilityLabel: l10n.passwordVisibility,
                onToggleVisibility: () => setState(() => _obscure = !_obscure),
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
    );
  }
}

/// Asks for the replacement address of an email account.
class _EmailChangeSheet extends StatefulWidget {
  const _EmailChangeSheet({required this.l10n});

  final AppLocalizations l10n;

  @override
  State<_EmailChangeSheet> createState() => _EmailChangeSheetState();
}

class _EmailChangeSheetState extends State<_EmailChangeSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(_email.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = widget.l10n;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                l10n.emailChangeTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.emailChangeBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthTextField(
                controller: _email,
                label: l10n.emailVerificationNewEmail,
                icon: PhosphorIconsRegular.envelopeSimple,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const <String>[AutofillHints.email],
                textInputAction: TextInputAction.done,
                validator: (String? value) => validateEmail(l10n, value),
                onFieldSubmitted: (_) => _submit(),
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
                child: Text(l10n.sendAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The blocking progress dialog of the irreversible account deletion.
class _DeleteProgressDialog extends StatefulWidget {
  const _DeleteProgressDialog({
    required this.l10n,
    required this.action,
    required this.onDeleted,
    required this.onFailed,
  });

  final AppLocalizations l10n;
  final Future<void> Function() action;
  final VoidCallback onDeleted;
  final ValueChanged<String> onFailed;

  @override
  State<_DeleteProgressDialog> createState() => _DeleteProgressDialogState();
}

class _DeleteProgressDialogState extends State<_DeleteProgressDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    try {
      await widget.action();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onDeleted();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onFailed(authFailureMessage(
              widget.l10n,
              failure,
              numbers: appNumbersOf(context),
            ));
    } on Object {
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onFailed(widget.l10n.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return PopScope(
      canPop: false,
      child: Center(
        child: Material(
          color: AppSheets.surfaceColor(theme),
          shape: AppSheets.surfaceShape(theme),
          elevation: AppSheets.surfaceElevation(theme),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  widget.l10n.deleteAccountProgressing,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
