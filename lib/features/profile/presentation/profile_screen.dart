import 'dart:async';

import 'package:anilord/core/constants/countries.dart';
import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_text_styles.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_avatar.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:anilord/core/widgets/dock_inset.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/change_limits.dart';
import 'package:anilord/features/auth/domain/email_mask.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';
import 'package:anilord/features/auth/presentation/widgets/birth_date_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/country_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/profile_photo.dart';
import 'package:anilord/features/auth/presentation/widgets/username_field.dart';
import 'package:anilord/features/profile/presentation/reauth_password_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';
import 'package:anilord/features/sync/data/sync_providers.dart';
import 'package:anilord/features/sync/data/sync_scheduler.dart';
import 'package:anilord/features/sync/data/sync_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;
  bool _syncingNow = false;
  bool _guestPromptChecked = false;
  bool _serverOffsetLoading = false;
  bool _serverOffsetLoaded = false;
  Duration _serverOffset = Duration.zero;
  Timer? _unlockTimer;
  DateTime? _scheduledUnlockAt;

  AppUser get _user =>
      ref.read(authControllerProvider).asData?.value ?? const AppUser.guest();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowGuestSyncPrompt();
      unawaited(_ensureServerOffset());
    });
  }

  @override
  void dispose() {
    _unlockTimer?.cancel();
    super.dispose();
  }

  DateTime _now() => DateTime.now().toUtc().add(_serverOffset);

  Future<void> _ensureServerOffset() async {
    if (_serverOffsetLoaded || _serverOffsetLoading) return;
    final AppUser user =
        ref.read(authControllerProvider).asData?.value ?? const AppUser.guest();
    if (user.isGuest) return;
    _serverOffsetLoading = true;
    try {
      // One server timestamp per session: the countdown is based on server
      // time even when the device clock is wrong.
      final DateTime server = await ref
          .read(authControllerProvider.notifier)
          .serverNow();
      final Duration offset = server.toUtc().difference(DateTime.now().toUtc());
      if (!mounted) return;
      setState(() {
        _serverOffset = offset;
        _serverOffsetLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _serverOffsetLoaded = true);
    } finally {
      _serverOffsetLoading = false;
    }
  }

  void _scheduleUnlockRefresh(DateTime? a, DateTime? b) {
    DateTime? earliest;
    for (final DateTime? candidate in <DateTime?>[a, b]) {
      if (candidate == null) continue;
      if (earliest == null || candidate.isBefore(earliest)) {
        earliest = candidate;
      }
    }
    if (earliest == null) {
      _unlockTimer?.cancel();
      _unlockTimer = null;
      _scheduledUnlockAt = null;
      return;
    }
    if (_scheduledUnlockAt == earliest) return;
    _scheduledUnlockAt = earliest;
    _unlockTimer?.cancel();
    Duration delay = earliest.difference(_now());
    if (delay.isNegative) delay = Duration.zero;
    _unlockTimer = Timer(delay + const Duration(milliseconds: 150), () {
      _scheduledUnlockAt = null;
      if (mounted) setState(() {});
    });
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
    // Taken before the dialog opens: its own context is gone after the pop.
    final GoRouter router = GoRouter.of(context);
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
              router.push(AppRoutes.register);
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

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } on AuthFailure catch (failure) {
      if (mounted) {
        _message(
          authFailureMessage(l10n, failure, numbers: appNumbersOf(context)),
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

  Future<bool?> _showLockedPopup({
    required String fieldName,
    required DateTime nextChangeAt,
  }) {
    return AppSheets.centered<bool>(
      context,
      builder: (BuildContext context) => _ChangeLockedPopup(
        fieldName: fieldName,
        nextChangeAt: nextChangeAt,
        now: _now,
      ),
    );
  }

  Future<void> _editDisplayName() async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    await _ensureServerOffset();
    if (!mounted) return;
    final DateTime? next = nextDisplayNameChangeAt(
      user.displayNameChangedAt,
      now: _now(),
    );
    if (next != null) {
      final bool? unlocked = await _showLockedPopup(
        fieldName: l10n.displayNameLabel,
        nextChangeAt: next,
      );
      if (unlocked == true && mounted) await _editDisplayName();
      return;
    }
    await AppSheets.show<void>(
      context,
      title: l10n.editDisplayNameTitle,
      body: _DisplayNameEditor(current: user.displayName),
    );
  }

  Future<void> _editUsername() async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    await _ensureServerOffset();
    if (!mounted) return;
    final DateTime? next = nextUsernameChangeAt(
      user.usernameChangedAt,
      now: _now(),
    );
    if (next != null) {
      final bool? unlocked = await _showLockedPopup(
        fieldName: l10n.usernameLabel,
        nextChangeAt: next,
      );
      if (unlocked == true && mounted) await _editUsername();
      return;
    }
    await AppSheets.show<void>(
      context,
      title: l10n.editUsernameTitle,
      body: _UsernameEditor(
        current: user.username ?? '',
        displayNameHint: user.displayName,
      ),
    );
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
          .updateDetails(age: age, birthDate: birthDateFromAge(age));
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
          .updateDetails(countryCode: country.code);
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

  /// Removes one linked provider after confirmation. A sensitive action: if
  /// Firebase asks for a recent login, reauthenticate once and retry.
  Future<void> _unlink(String provider) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String label = provider == 'google'
        ? l10n.googleProviderLabel
        : l10n.emailProviderLabel;
    final bool? confirmed = await AppSheets.dialog<bool>(
      context,
      title: l10n.unlinkProviderTitle(label),
      message: l10n.unlinkProviderBody(label),
      secondaryLabel: l10n.cancel,
      secondaryValue: false,
      primaryLabel: l10n.unlinkAction,
      primaryValue: true,
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    await _guard(() async {
      try {
        await ref
            .read(authControllerProvider.notifier)
            .unlinkProvider(provider);
      } on AuthRequiresRecentLoginFailure {
        await _reauthForSensitiveAction();
        if (!mounted) return;
        await ref
            .read(authControllerProvider.notifier)
            .unlinkProvider(provider);
      }
      if (mounted) _message(l10n.providerUnlinked);
    });
  }

  Future<void> _reauthForSensitiveAction() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    if (user.hasProvider('google') && !user.hasProvider('email')) {
      await ref
          .read(authControllerProvider.notifier)
          .reauthenticate(google: true);
      return;
    }
    if (user.hasProvider('google') && user.hasProvider('email')) {
      await ref
          .read(authControllerProvider.notifier)
          .reauthenticate(google: true);
      return;
    }
    final String? password = await AppSheets.raw<String>(
      context,
      builder: (BuildContext context) => ReauthPasswordSheet(l10n: l10n),
    );
    if (password == null || password.isEmpty) {
      throw const AuthInvalidCredentialsFailure();
    }
    await ref
        .read(authControllerProvider.notifier)
        .reauthenticate(password: password);
  }

  /// The new address goes through verify-before-update, so the account keeps
  /// its current address until the new one is verified.
  Future<void> _changeEmail() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // The sheet sends the request itself, so a rejected address stays on the
    // field as a red line instead of closing the sheet.
    final bool? sent = await AppSheets.raw<bool>(
      context,
      builder: (BuildContext context) => _EmailChangeSheet(l10n: l10n),
    );
    if (sent != true || !mounted) return;
    _message(l10n.emailVerificationChangeSent);
  }

  SyncMode get _syncMode {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    return SyncModeX.fromName(prefs.getString(SyncModeX.preferenceKey));
  }

  String _syncModeLabel(AppLocalizations l10n, SyncMode mode) => switch (mode) {
    SyncMode.off => l10n.syncModeOff,
    SyncMode.instant => l10n.syncModeInstant,
    SyncMode.hourly => l10n.syncModeHourly,
    SyncMode.sixHours => l10n.syncModeSixHours,
    SyncMode.daily => l10n.syncModeDaily,
  };

  String _syncModeHint(AppLocalizations l10n, SyncMode mode) => switch (mode) {
    SyncMode.off => l10n.syncModeOffHint,
    SyncMode.instant => l10n.syncModeInstantHint,
    SyncMode.hourly => l10n.syncModeScheduledHint,
    SyncMode.sixHours => l10n.syncModeScheduledHint,
    SyncMode.daily => l10n.syncModeScheduledHint,
  };

  Future<void> _chooseSyncMode() async {
    if (_busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SyncMode current = _syncMode;
    final SyncMode? selected = await AppSheets.show<SyncMode>(
      context,
      title: l10n.syncModeTitle,
      subtitle: l10n.syncModeSubtitle,
      body: Builder(
        builder: (BuildContext sheetContext) => _SyncModeList(
          selected: current,
          l10n: l10n,
          onSelected: (SyncMode mode) => Navigator.of(sheetContext).pop(mode),
        ),
      ),
    );
    if (selected == null || selected == current || !mounted) return;
    final AppUser user = _user;
    if (user.isGuest) return;
    await _guard(() async {
      await ref
          .read(sharedPreferencesProvider)
          .setString(SyncModeX.preferenceKey, selected.name);
      await ref
          .read(syncServiceProvider)
          .attach(user.id, enabled: true, mode: selected);
      await SyncScheduler.apply(selected);
      if (mounted) {
        setState(() {});
        _message(l10n.syncModeChanged);
      }
    });
  }

  Future<void> _syncNow() async {
    if (_syncingNow || _busy) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppUser user = _user;
    if (user.isGuest) return;
    setState(() => _syncingNow = true);
    try {
      final bool ok = await ref.read(syncServiceProvider).syncNow(uid: user.id);
      if (!mounted) return;
      _message(ok ? l10n.syncNowSuccess : l10n.syncNowFailed);
    } catch (_) {
      if (mounted) _message(l10n.syncNowFailed);
    } finally {
      if (mounted) setState(() => _syncingNow = false);
    }
  }

  String _formatSyncTime(BuildContext context, DateTime? at) {
    if (at == null) return AppLocalizations.of(context).syncNever;
    final DateTime local = at.toLocal();
    final MaterialLocalizations material = MaterialLocalizations.of(context);
    final String date = material.formatMediumDate(local);
    final String time = material.formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '$date • $time';
  }

  Widget _syncSection(BuildContext context, SyncState state) {
    final ThemeData theme = Theme.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SyncMode mode = _syncMode;
    final bool working = _syncingNow || state.status == SyncStatus.syncing;
    final String status = syncStatusText(l10n, mode, state.status);
    return SettingsSection(
      title: l10n.syncLabel,
      children: <Widget>[
        SettingsRow(
          icon: AppIcons.arrowsClockwise,
          title: l10n.syncModeTitle,
          value: _syncModeLabel(l10n, mode),
          subtitle: _syncModeHint(l10n, mode),
          onTap: _busy ? null : _chooseSyncMode,
        ),
        SettingsRow(
          icon: AppIcons.clockCounterClockwise,
          title: l10n.syncLastTimeTitle,
          value: _formatSyncTime(context, state.lastSyncedAt),
        ),
        if (state.pendingChanges > 0)
          SettingsRow(
            icon: AppIcons.cloudArrowUp,
            title: l10n.syncPendingTitle,
            value: l10n.syncPendingCount(state.pendingChanges),
          ),
        SettingsRow(
          icon: AppIcons.arrowClockwise,
          title: l10n.syncNowAction,
          subtitle: status,
          enabled: !working && !_busy,
          onTap: working ? null : _syncNow,
          trailing: working
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                )
              : null,
        ),
      ],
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
      } on AuthFailure catch (failure) {
        if (mounted) {
          _message(
            authFailureMessage(l10n, failure, numbers: appNumbersOf(context)),
          );
        }
        return;
      } catch (_) {
        if (mounted) _message(l10n.authErrorUnknown);
        return;
      }
    } else if (user.hasProvider('google')) {
      try {
        await ref
            .read(authControllerProvider.notifier)
            .reauthenticate(google: true);
      } on AuthFailure catch (failure) {
        if (mounted) {
          _message(
            authFailureMessage(l10n, failure, numbers: appNumbersOf(context)),
          );
        }
        return;
      } catch (_) {
        if (mounted) _message(l10n.authErrorUnknown);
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
    final DateTime? nextDisplayName = user.isGuest
        ? null
        : nextDisplayNameChangeAt(user.displayNameChangedAt, now: _now());
    final DateTime? nextUsername = user.isGuest
        ? null
        : nextUsernameChangeAt(user.usernameChangedAt, now: _now());
    if (!user.isGuest) {
      _scheduleUnlockRefresh(nextDisplayName, nextUsername);
      if (!_serverOffsetLoaded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_ensureServerOffset());
        });
      }
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: AppColors.transparent,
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
                  ? AppIcons.arrowRight
                  : AppIcons.arrowLeft,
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
            DockInsetScope.outsidePadding(context, extra: AppSpacing.xl),
          ),
          children: <Widget>[
            _header(user, l10n, scheme),
            if (!user.isGuest) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              SettingsSection(
                title: l10n.accountInfoSection,
                children: <Widget>[
                  SettingsRow(
                    icon: AppIcons.identificationBadge,
                    title: l10n.displayNameLabel,
                    value: user.displayName,
                    trailing: nextDisplayName == null
                        ? null
                        : const _LockedClockIcon(),
                    onTap: _busy ? null : _editDisplayName,
                  ),
                  SettingsRow(
                    icon: AppIcons.at,
                    title: l10n.usernameLabel,
                    value: user.username == null ? null : '@${user.username}',
                    trailing: nextUsername == null
                        ? null
                        : const _LockedClockIcon(),
                    onTap: _busy ? null : _editUsername,
                  ),
                  SettingsRow(
                    icon: AppIcons.envelopeSimple,
                    title: l10n.emailLabel,
                    value: user.email == null
                        ? l10n.notSet
                        : maskEmail(user.email!),
                    onTap: user.hasProvider('email') && !_busy
                        ? _changeEmail
                        : null,
                  ),
                  SettingsRow(
                    icon: AppIcons.calendarBlank,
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
                    icon: AppIcons.globe,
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
                    icon: AppIcons.translate,
                    title: l10n.appLanguageLabel,
                    value: language == 'ar'
                        ? l10n.languageArabic
                        : l10n.languageEnglish,
                    onTap: () =>
                        _chooseLanguage(language == 'ar' ? 'en' : 'ar'),
                  ),
                  SettingsRow(
                    icon: AppIcons.clockCounterClockwise,
                    title: l10n.joinedLabel,
                    value: user.joinedAt == null
                        ? l10n.notSet
                        : MaterialLocalizations.of(context)
                              .formatShortDate(user.joinedAt!.toLocal()),
                  ),
                ],
              ),
              ValueListenableBuilder<SyncState>(
                valueListenable: ref.read(syncServiceProvider).syncState,
                builder: (
                  BuildContext context,
                  SyncState state,
                  Widget? child,
                ) => _syncSection(context, state),
              ),
              SettingsSection(
                title: l10n.accountSettingsSection,
                children: <Widget>[
                  SettingsRow(
                    icon: AppIcons.lockSimple,
                    title: l10n.changePasswordTitle,
                    onTap: _busy ? null : _editPassword,
                  ),
                  SettingsRow(
                    icon: AppIcons.linkSimple,
                    title: l10n.linkingTitle,
                    footer: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _linkedRow(
                          l10n.googleProviderLabel,
                          user.hasProvider('google'),
                          l10n,
                          scheme,
                          provider: 'google',
                          canUnlink: user.providers.length > 1,
                        ),
                        _linkedRow(
                          l10n.emailProviderLabel,
                          user.hasProvider('email'),
                          l10n,
                          scheme,
                          provider: 'email',
                          canUnlink: user.providers.length > 1,
                        ),
                      ],
                    ),
                  ),
                  SettingsRow(
                    icon: AppIcons.signOut,
                    title: l10n.signOutAction,
                    destructive: true,
                    onTap: _busy ? null : _signOut,
                  ),
                  SettingsRow(
                    icon: AppIcons.trash,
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
    ColorScheme scheme, {
    required String provider,
    required bool canUnlink,
  }) {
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
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  AppIcons.checkCircleFill,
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
                if (canUnlink)
                  TextButton(
                    onPressed: _busy ? null : () => _unlink(provider),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      foregroundColor: scheme.error,
                      textStyle: theme.textTheme.labelSmall,
                    ),
                    child: Text(l10n.unlinkAction),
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
                            AppIcons.camera,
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
            AppIcons.imageSquare,
            l10n.chooseFromGallery,
            () => Navigator.of(context).pop(const _AvatarChoice.pick()),
          ),
          if (hasPhoto)
            tile(
              AppIcons.trash,
              l10n.removePhoto,
              () => Navigator.of(context).pop(const _AvatarChoice.remove()),
            ),
        ],
      ),
    );
  }
}

class _LockedClockIcon extends StatelessWidget {
  const _LockedClockIcon();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Icon(
      AppIcons.clock,
      size: 15,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
    );
  }
}

/// Small live countdown shown when a locked field is tapped. The timer lives
/// only while this popup is mounted. At zero it closes with `true`, so the
/// caller opens the editor without a restart.
class _ChangeLockedPopup extends StatefulWidget {
  const _ChangeLockedPopup({
    required this.fieldName,
    required this.nextChangeAt,
    required this.now,
  });

  final String fieldName;
  final DateTime nextChangeAt;
  final DateTime Function() now;

  @override
  State<_ChangeLockedPopup> createState() => _ChangeLockedPopupState();
}

class _ChangeLockedPopupState extends State<_ChangeLockedPopup> {
  Timer? _timer;
  Duration _remaining = Duration.zero;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _remaining = remainingChangeDelay(widget.nextChangeAt, widget.now());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  void _tick() {
    if (!mounted || _closed) return;
    final Duration left = remainingChangeDelay(
      widget.nextChangeAt,
      widget.now(),
    );
    if (left <= Duration.zero) {
      _timer?.cancel();
      _timer = null;
      _closed = true;
      Navigator.of(context).pop(true);
      return;
    }
    if (left != _remaining) setState(() => _remaining = left);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppNumbers numbers = appNumbersOf(context);
    final MaterialLocalizations material = MaterialLocalizations.of(context);
    final CountdownParts parts = CountdownParts.fromDuration(_remaining);
    final DateTime local = widget.nextChangeAt.toLocal();
    final String nextText =
        '${material.formatShortDate(local)} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';

    Widget cell(String value, String label) => SizedBox(
      width: 58,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AnimatedSwitcher(
            duration: AppDurations.fast,
            switchInCurve: AppCurves.standard,
            switchOutCurve: AppCurves.standard,
            transitionBuilder: (Widget child, Animation<double> animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: Text(
              numbers.text(value),
              key: ValueKey<String>(value),
              textDirection: TextDirection.ltr,
              style: AppTextStyles.numeric(
                theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

    final Widget colon = Padding(
      padding: const EdgeInsetsDirectional.only(top: 2),
      child: Text(
        ':',
        style: AppTextStyles.numeric(
          theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                AppIcons.lockSimple,
                size: 26,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            widget.fieldName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  cell(
                    CountdownParts.twoDigits(parts.days),
                    l10n.countdownDays,
                  ),
                  colon,
                  cell(
                    CountdownParts.twoDigits(parts.hours),
                    l10n.countdownHours,
                  ),
                  colon,
                  cell(
                    CountdownParts.twoDigits(parts.minutes),
                    l10n.countdownMinutes,
                  ),
                  colon,
                  cell(
                    CountdownParts.twoDigits(parts.seconds),
                    l10n.countdownSeconds,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.nextChangeDate(nextText),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 46),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: Text(l10n.okAction),
          ),
        ],
      ),
    );
  }
}

class _DisplayNameEditor extends ConsumerStatefulWidget {
  const _DisplayNameEditor({required this.current});

  final String current;

  @override
  ConsumerState<_DisplayNameEditor> createState() => _DisplayNameEditorState();
}

class _DisplayNameEditorState extends ConsumerState<_DisplayNameEditor> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.current,
  );
  final FocusNode _focus = FocusNode();
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _isValid(AppLocalizations l10n) {
    return validateDisplayName(l10n, _controller.text) == null &&
        _controller.text.trim() != widget.current.trim();
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (!_isValid(l10n)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .updateDisplayName(_controller.text.trim());
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
      AppToast.success(context, l10n.displayNameUpdated);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      final String message = authFailureMessage(
        l10n,
        failure,
        numbers: appNumbersOf(context),
      );
      setState(() {
        _saving = false;
        _error = message;
      });
      AppToast.error(context, message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n.authErrorUnknown;
      });
      AppToast.error(context, l10n.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? validation = _controller.text.trim().isEmpty
        ? null
        : validateDisplayName(l10n, _controller.text);
    final String? shownError = _error ?? validation;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AuthTextField(
            controller: _controller,
            focusNode: _focus,
            autofocus: true,
            label: l10n.displayNameLabel,
            icon: AppIcons.user,
            textInputAction: TextInputAction.done,
            autofillHints: const <String>[AutofillHints.name],
            enabled: !_saving && !_saved,
            onChanged: (_) => setState(() => _error = null),
            onFieldSubmitted: (_) => _save(),
          ),
          if (shownError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              shownError,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _isValid(l10n) && !_saving && !_saved ? _save : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : _saved
                ? const Icon(AppIcons.check, size: 20)
                : Text(l10n.saveChanges),
          ),
        ],
      ),
    );
  }
}

class _UsernameEditor extends ConsumerStatefulWidget {
  const _UsernameEditor({required this.current, required this.displayNameHint});

  final String current;
  final String displayNameHint;

  @override
  ConsumerState<_UsernameEditor> createState() => _UsernameEditorState();
}

class _UsernameEditorState extends ConsumerState<_UsernameEditor> {
  final GlobalKey<UsernameFieldState> _fieldKey =
      GlobalKey<UsernameFieldState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.current,
  );
  final FocusNode _focus = FocusNode();
  late String _verified = normalizeUsername(widget.current);
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _normalized => normalizeUsername(_controller.text);

  bool get _canSave {
    final String typed = _normalized;
    if (typed.isEmpty || _saving || _saved) return false;
    if (typed == normalizeUsername(widget.current)) return false;
    return _verified.isNotEmpty && _verified == typed;
  }

  Future<void> _save() async {
    if (!_canSave) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String username = _normalized;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).updateUsername(username);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
      AppToast.success(context, l10n.usernameUpdated);
      await Future<void>.delayed(const Duration(milliseconds: 220));
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on AuthUsernameTakenFailure catch (failure) {
      if (!mounted) return;
      // The race was lost: show «مأخوذ» and fresh verified suggestions.
      _fieldKey.currentState?.markTaken();
      final String message = authFailureMessage(
        l10n,
        failure,
        numbers: appNumbersOf(context),
      );
      setState(() {
        _saving = false;
        _verified = '';
        _error = message;
      });
      AppToast.error(context, message);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      final String message = authFailureMessage(
        l10n,
        failure,
        numbers: appNumbersOf(context),
      );
      setState(() {
        _saving = false;
        _error = message;
      });
      AppToast.error(context, message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n.authErrorUnknown;
      });
      AppToast.error(context, l10n.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          UsernameField(
            key: _fieldKey,
            controller: _controller,
            focusNode: _focus,
            autofocus: true,
            initialUsername: widget.current,
            displayNameHint: widget.displayNameHint,
            label: l10n.usernameLabel,
            enabled: !_saving && !_saved,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _save(),
            onStatusChanged: (String available) {
              if (!mounted) return;
              if (available != _verified) {
                setState(() {
                  _verified = available;
                  _error = null;
                });
              }
            },
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _canSave ? _save : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              textStyle: theme.textTheme.labelLarge,
            ),
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : _saved
                ? const Icon(AppIcons.check, size: 20)
                : Text(l10n.saveChanges),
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
                icon: AppIcons.lockSimple,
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
                icon: AppIcons.lock,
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
                icon: AppIcons.lock,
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
              border: const OutlineInputBorder(
                borderRadius: AppRadii.largeShape,
                borderSide: BorderSide.none,
              ),
              enabledBorder: const OutlineInputBorder(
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

/// The line under the sync control: what the sync is doing right now.
String syncStatusText(AppLocalizations l10n, SyncMode mode, SyncStatus status) {
  if (mode.isOff || status == SyncStatus.off) return l10n.syncStatusOff;
  switch (status) {
    case SyncStatus.off:
      return l10n.syncStatusOff;
    case SyncStatus.idle:
      return l10n.syncStatusIdle;
    case SyncStatus.syncing:
      return l10n.syncStatusSyncing;
    case SyncStatus.synced:
      return l10n.syncStatusSynced;
    case SyncStatus.offline:
      return l10n.syncStatusOffline;
    case SyncStatus.error:
      return l10n.syncStatusError;
    case SyncStatus.throttled:
      return l10n.syncStatusThrottled;
  }
}

class _SyncModeList extends StatelessWidget {
  const _SyncModeList({
    required this.selected,
    required this.l10n,
    required this.onSelected,
  });

  final SyncMode selected;
  final AppLocalizations l10n;
  final ValueChanged<SyncMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    String label(SyncMode mode) => switch (mode) {
      SyncMode.off => l10n.syncModeOff,
      SyncMode.instant => l10n.syncModeInstant,
      SyncMode.hourly => l10n.syncModeHourly,
      SyncMode.sixHours => l10n.syncModeSixHours,
      SyncMode.daily => l10n.syncModeDaily,
    };
    String hint(SyncMode mode) => switch (mode) {
      SyncMode.off => l10n.syncModeOffHint,
      SyncMode.instant => l10n.syncModeInstantHint,
      SyncMode.hourly => l10n.syncModeScheduledHint,
      SyncMode.sixHours => l10n.syncModeScheduledHint,
      SyncMode.daily => l10n.syncModeScheduledHint,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final SyncMode mode in SyncMode.values)
          InkWell(
            onTap: () => onSelected(mode),
            borderRadius: AppRadii.largeShape,
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    mode == selected
                        ? AppIcons.checkCircleFill
                        : AppIcons.circle,
                    size: 22,
                    color: mode == selected
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(label(mode), style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 2),
                        Text(
                          hint(mode),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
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
                icon: AppIcons.lockSimple,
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
class _EmailChangeSheet extends ConsumerStatefulWidget {
  const _EmailChangeSheet({required this.l10n});

  final AppLocalizations l10n;

  @override
  ConsumerState<_EmailChangeSheet> createState() => _EmailChangeSheetState();
}

class _EmailChangeSheetState extends ConsumerState<_EmailChangeSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .verifyBeforeUpdateEmail(_email.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = failure is AuthEmailInUseFailure
            ? widget.l10n.emailChangeTaken
            : authFailureMessage(
                widget.l10n,
                failure,
                numbers: appNumbersOf(context),
              );
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.l10n.authErrorUnknown;
      });
    }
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
                icon: AppIcons.envelopeSimple,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const <String>[AutofillHints.email],
                textInputAction: TextInputAction.done,
                enabled: !_busy,
                errorText: _error,
                validator: (String? value) => validateEmail(l10n, value),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _busy ? null : _submit,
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
      widget.onFailed(
        authFailureMessage(
          widget.l10n,
          failure,
          numbers: appNumbersOf(context),
        ),
      );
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
