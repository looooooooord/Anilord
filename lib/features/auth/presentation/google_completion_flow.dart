import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/constants/countries.dart';
import 'package:anilord/core/diagnostics/diagnostics_log.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_failure_text.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/birth_date_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/country_picker.dart';
import 'package:anilord/features/auth/presentation/widgets/profile_photo.dart';
import 'package:anilord/features/auth/presentation/widgets/username_field.dart';

/// The Google completion flow: three light pages — name and handle, photo,
/// about — then one save and straight into the app.
///
/// Every page is laid out at the same height, its text is driven by
/// controllers so a keystroke never rebuilds the page, and the handle
/// suggestion is checked in the background before the page is shown; it is
/// ready to accept with one tap.
class GoogleCompletionFlow extends ConsumerStatefulWidget {
  const GoogleCompletionFlow({required this.onCompleted, super.key});

  /// Counts full-page builds, so a test can prove a keystroke does not cause
  /// one.
  @visibleForTesting
  static int debugBuilds = 0;

  final VoidCallback onCompleted;

  @override
  ConsumerState<GoogleCompletionFlow> createState() =>
      _GoogleCompletionFlowState();
}

class _GoogleCompletionFlowState extends ConsumerState<GoogleCompletionFlow> {
  static const Duration _pageDuration = Duration(milliseconds: 280);
  static const Duration _successDuration = Duration(milliseconds: 700);

  final PageController _pages = PageController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _username = TextEditingController();

  final ValueNotifier<bool> _nameValid = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _usernameFree = ValueNotifier<bool>(false);
  final ValueNotifier<String?> _suggestion = ValueNotifier<String?>(null);
  final ValueNotifier<bool> _confirmed = ValueNotifier<bool>(false);
  final ValueNotifier<DateTime?> _birthDate = ValueNotifier<DateTime?>(null);
  final ValueNotifier<AppCountry?> _country = ValueNotifier<AppCountry?>(null);

  int _page = 0;
  int _highestPage = 0;
  bool _saving = false;
  bool _done = false;
  String? _error;
  String? _avatarDataUrl;
  String? _googlePhoto;
  bool _useGooglePhoto = false;
  bool _skipPhoto = false;
  int _attempt = 0;
  DateTime? _openedAt;

  ProviderSubscription<AsyncValue<AppUser?>>? _authSub;

  @override
  void initState() {
    super.initState();
    // The session can resolve after this screen mounts; prefill then.
    _authSub = ref.listenManual<AsyncValue<AppUser?>>(
      authControllerProvider,
      (AsyncValue<AppUser?>? previous, AsyncValue<AppUser?> next) {
        if (next.asData?.value != null) _hydrateFromUser();
      },
    );
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    _name.text = user?.displayName ?? '';
    _username.text = user?.username ?? '';
    _birthDate.value = user?.birthDate;
    final String? code = user?.countryCode;
    if (code != null && code.isNotEmpty) {
      for (final AppCountry country in kAppCountries) {
        if (country.code == code) {
          _country.value = country;
          break;
        }
      }
    }
    final String? avatar = user?.avatarUrl;
    if (avatar != null && avatar.startsWith('http')) {
      _googlePhoto = avatar;
      _useGooglePhoto = true;
    } else {
      _avatarDataUrl = avatar;
    }
    _nameValid.value = _name.text.trim().length >= 2;
    _usernameFree.value = (_username.text.isNotEmpty);
    _page = _firstMissingPage(user);
    _highestPage = _page;
    _confirmed.value = _birthDate.value != null;
    _openedAt = DateTime.now();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The session may resolve one frame after this screen mounts; prefill
      // then, so a slow cold start never shows empty fields.
      _hydrateFromUser();
      unawaited(_prepareSuggestion(
        ref.read(authControllerProvider).asData?.value,
      ));
      _trackPage(_page);
    });
  }

  @override
  void dispose() {
    _authSub?.close();
    _pages.dispose();
    _name.dispose();
    _username.dispose();
    _nameValid.dispose();
    _usernameFree.dispose();
    _suggestion.dispose();
    _confirmed.dispose();
    _birthDate.dispose();
    _country.dispose();
    super.dispose();
  }

  /// Resume at the first page that is still missing something.
  int _firstMissingPage(AppUser? user) {
    if (user == null) return 0;
    if (user.displayName.trim().length < 2 || (user.username ?? '').isEmpty) {
      return 0;
    }
    if (user.avatarUrl == null || user.avatarUrl!.isEmpty) return 1;
    if (user.birthDate == null || user.countryCode == null) return 2;
    return 2;
  }

  void _hydrateFromUser() {
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    if (user == null || !mounted) return;
    if (_name.text.isEmpty && user.displayName.isNotEmpty) {
      _name.text = user.displayName;
    }
    if (_username.text.isEmpty && (user.username ?? '').isNotEmpty) {
      _username.text = user.username!;
    }
    if (_birthDate.value == null) _birthDate.value = user.birthDate;
    _nameValid.value = _name.text.trim().length >= 2;
    _usernameFree.value = _username.text.isNotEmpty;
    final int page = _firstMissingPage(user);
    if (page != _page) {
      setState(() {
        _page = page;
        if (page > _highestPage) _highestPage = page;
      });
    }
  }

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  void _trackPage(int page) {
    _openedAt ??= DateTime.now();
    final DiagnosticsSpan span =
        DiagnosticsLog.instance.startSpan('completion', 'page-$page');
    WidgetsBinding.instance.endOfFrame.then((_) {
      span.stop();
      final DateTime? opened = _openedAt;
      if (opened != null) {
        DiagnosticsLog.instance.event(
          'completion',
          'page-$page interactive ${DateTime.now().difference(opened).inMilliseconds}ms',
        );
      }
    });
  }

  /// The first free suggested handle, checked while page 1 opens.
  Future<void> _prepareSuggestion(AppUser? user) async {
    if ((_username.text).isNotEmpty) return;
    final List<String> candidates = suggestUsernames('', user?.displayName ?? '');
    final AuthController auth = ref.read(authControllerProvider.notifier);
    for (final String candidate in candidates.take(4)) {
      try {
        if (await auth.checkUsernameAvailable(candidate)) {
          if (!mounted) return;
          _suggestion.value = candidate;
          return;
        }
      } on Object {
        // A failed check simply leaves the field to the user.
      }
    }
  }

  void _acceptSuggestion() {
    final String? value = _suggestion.value;
    if (value == null) return;
    _username.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _suggestion.value = null;
  }

  void _goTo(int page) {
    if (page == _page) return;
    setState(() {
      _page = page;
      _error = null;
      if (page > _highestPage) _highestPage = page;
    });
    _openedAt = DateTime.now();
    if (_reduceMotion) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: _pageDuration,
        curve: Curves.easeInOutCubic,
      );
    }
    _trackPage(page);
  }

  Future<void> _next() async {
    if (_page < 2) {
      FocusScope.of(context).unfocus();
      _goTo(_page + 1);
      return;
    }
    await _save();
  }

  Future<void> _save() async {
    if (_saving) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AuthController auth = ref.read(authControllerProvider.notifier);
    final AppUser? user = ref.read(authControllerProvider).asData?.value;
    final DateTime? birthDate = _birthDate.value;
    if (birthDate == null) {
      setState(() => _error = l10n.birthDateChoose);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _attempt++;
    });
    final int attempt = _attempt;
    try {
      await auth.updateProfile(
        displayName: _name.text.trim(),
        username: normalizeUsername(_username.text).isEmpty
            ? (user?.username ?? '')
            : normalizeUsername(_username.text),
        avatarUrl: _skipPhoto
            ? null
            : (_useGooglePhoto ? _googlePhoto : _avatarDataUrl),
        clearAvatar: _skipPhoto,
        initialProfile: true,
      );
      await auth.updateDetails(
        age: ageFromBirthDate(birthDate),
        birthDate: birthDate,
        countryCode: _country.value?.code,
        profileComplete: true,
      );
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _saving = false;
        _done = true;
      });
      await Future<void>.delayed(_successDuration);
      if (mounted) widget.onCompleted();
    } on AuthFailure catch (failure) {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _saving = false;
        _error = authFailureMessage(l10n, failure);
      });
    } on Object {
      if (!mounted || attempt != _attempt) return;
      setState(() {
        _saving = false;
        _error = l10n.authErrorUnknown;
      });
    }
  }

  Future<void> _pickPhoto() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      final String? data = await pickProfilePhoto(context, l10n: l10n);
      if (data == null || !mounted) return;
      setState(() {
        _avatarDataUrl = data;
        _useGooglePhoto = false;
        _skipPhoto = false;
      });
    } on PhotoTooLargeException {
      if (mounted) setState(() => _error = l10n.photoTooLarge);
    } on Object {
      if (mounted) setState(() => _error = l10n.avatarPickFailed);
    }
  }

  Future<void> _pickBirthDateNow() async {
    final DateTime? picked = await pickBirthDate(
      context,
      current: _birthDate.value,
    );
    if (picked == null || !mounted) return;
    _birthDate.value = picked;
    _confirmed.value = true;
    setState(() {});
  }

  Future<void> _pickCountryNow() async {
    final AppCountry? picked = await pickCountry(
      context,
      current: _country.value?.code,
    );
    if (picked == null || !mounted) return;
    _country.value = picked;
    setState(() {});
  }

  Future<void> _exit() async {
    await ref.read(authControllerProvider.notifier).signOut();
    widget.onCompleted();
  }

  bool get _canContinue {
    if (_page == 0) {
      return _nameValid.value && _usernameFree.value;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    GoogleCompletionFlow.debugBuilds++;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final MediaQueryData media = MediaQuery.of(context);
    final double height =
        (media.size.height - media.viewInsets.bottom) * 0.9;

    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: height.clamp(360, media.size.height),
        child: AnimatedSwitcher(
          duration: _reduceMotion ? Duration.zero : AppDurations.fast,
          child: _done ? _success(theme, l10n) : _form(theme, scheme, l10n),
        ),
      ),
    );
  }

  Widget _success(ThemeData theme, AppLocalizations l10n) {
    return Center(
      key: const ValueKey<String>('done'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            PhosphorIconsFill.checkCircle,
            size: 44,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.completionReady, style: theme.textTheme.titleMedium),
        ],
      ),
    );
  }

  Widget _form(ThemeData theme, ColorScheme scheme, AppLocalizations l10n) {
    final String title = switch (_page) {
      0 => l10n.completionNameTitle,
      1 => l10n.completionPhotoTitle,
      _ => l10n.completionAboutTitle,
    };
    return Column(
      key: const ValueKey<String>('form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _header(theme, scheme, l10n, title),
        Expanded(
          child: PageView(
            controller: _pages,
            physics: const NeverScrollableScrollPhysics(),
            onPageChanged: (int page) {
              if (page != _page) _goTo(page);
            },
            children: <Widget>[
              _namePage(scheme, l10n),
              _photoPage(theme, scheme, l10n),
              _aboutPage(theme, scheme, l10n),
            ],
          ),
        ),
        _footer(theme, scheme, l10n),
      ],
    );
  }

  Widget _header(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
    String title,
  ) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (_page > 0)
                IconButton(
                  onPressed: _saving ? null : () => _goTo(_page - 1),
                  icon: Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? PhosphorIconsRegular.arrowRight
                        : PhosphorIconsRegular.arrowLeft,
                    size: 20,
                  ),
                  color: scheme.onSurfaceVariant,
                  tooltip: l10n.backLabel,
                ),
              Expanded(
                child: Text(title, style: theme.textTheme.titleLarge),
              ),
              IconButton(
                onPressed: _saving ? null : _exit,
                icon: const Icon(PhosphorIconsRegular.signOut, size: 20),
                color: scheme.onSurfaceVariant,
                tooltip: l10n.signOutAction,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              for (int i = 0; i < 3; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: _reduceMotion ? Duration.zero : AppDurations.fast,
                    height: 3,
                    margin: EdgeInsetsDirectional.only(
                      end: i == 2 ? 0 : AppSpacing.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: i <= _highestPage
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: 0.4),
                      borderRadius: AppRadii.pillShape,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _footer(ThemeData theme, ColorScheme scheme, AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.xs),
              child: Row(
                children: <Widget>[
                  Icon(
                    PhosphorIconsRegular.warningCircle,
                    size: 15,
                    color: scheme.error,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[
              _nameValid,
              _usernameFree,
              _confirmed,
            ]),
            builder: (BuildContext context, Widget? child) {
              final bool can = _canContinue;
              return FilledButton(
                onPressed: _saving || !can ? null : _next,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.pillShape,
                  ),
                  textStyle: theme.textTheme.labelLarge,
                ),
                child: _saving
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(l10n.completionSaving),
                        ],
                      )
                    : Text(
                        _page < 2 ? l10n.nextAction : l10n.saveChanges,
                      ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _namePage(ColorScheme scheme, AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        // Keystrokes update the controller and one notifier only; the page is
        // not rebuilt by its own field.
        TextField(
          controller: _name,
          textInputAction: TextInputAction.next,
          autofillHints: const <String>[AutofillHints.name],
          onChanged: (String value) {
            _nameValid.value = value.trim().length >= 2;
          },
          decoration: InputDecoration(
            labelText: l10n.displayNameLabel,
            prefixIcon: const Icon(PhosphorIconsRegular.user, size: 19),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        UsernameField(
          controller: _username,
          initialUsername:
              ref.read(authControllerProvider).asData?.value?.username,
          textInputAction: TextInputAction.done,
          onStatusChanged: (String available) {
            _usernameFree.value = available.isNotEmpty;
          },
        ),
        ValueListenableBuilder<String?>(
          valueListenable: _suggestion,
          builder: (BuildContext context, String? suggested, Widget? _) {
            if (suggested == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsetsDirectional.only(top: AppSpacing.xxs),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActionChip(
                  avatar: Icon(
                    PhosphorIconsRegular.sparkle,
                    size: 14,
                    color: scheme.primary,
                  ),
                  label: Text(
                    '@$suggested',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onPressed: _acceptSuggestion,
                  tooltip: l10n.useSuggestion,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _photoPage(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    final ImageProvider? image = _skipPhoto
        ? null
        : (_useGooglePhoto && _googlePhoto != null
            ? NetworkImage(_googlePhoto!)
            : (_avatarDataUrl != null
                ? MemoryImage(_dataFromDataUrl(_avatarDataUrl!))
                : null));
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      children: <Widget>[
        Center(
          child: RepaintBoundary(
            child: Container(
              width: 118,
              height: 118,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.surfaceContainerHighest,
                image: image == null ? null : DecorationImage(image: image, fit: BoxFit.cover),
              ),
              child: image == null
                  ? Icon(
                      PhosphorIconsRegular.user,
                      size: 46,
                      color: scheme.onSurfaceVariant,
                    )
                  : null,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_googlePhoto != null)
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _useGooglePhoto = true;
              _skipPhoto = false;
            }),
            icon: const Icon(PhosphorIconsRegular.googleLogo, size: 18),
            label: Text(l10n.useGooglePhoto),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 46),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
              side: BorderSide(
                color: _useGooglePhoto ? scheme.primary : scheme.outlineVariant,
              ),
            ),
          ),
        if (_googlePhoto != null) const SizedBox(height: AppSpacing.xs),
        FilledButton.tonalIcon(
          onPressed: _pickPhoto,
          icon: const Icon(PhosphorIconsRegular.imageSquare, size: 18),
          label: Text(l10n.chooseFromGallery),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.pillShape,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextButton(
          onPressed: () => setState(() {
            _skipPhoto = true;
            _useGooglePhoto = false;
            _avatarDataUrl = null;
          }),
          child: Text(l10n.skipAction),
        ),
      ],
    );
  }

  Widget _aboutPage(ThemeData theme, ColorScheme scheme, AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      children: <Widget>[
        _aboutRow(
          theme,
          scheme,
          icon: PhosphorIconsRegular.calendarBlank,
          label: l10n.birthDateChoose,
          value: _birthDate.value == null
              ? l10n.notSet
              : formatBirthDate(l10n, _birthDate.value!),
          onTap: _pickBirthDateNow,
        ),
        const SizedBox(height: AppSpacing.xs),
        _aboutRow(
          theme,
          scheme,
          icon: PhosphorIconsRegular.globe,
          label: l10n.countryLabel,
          value: _country.value?.name(
                Localizations.localeOf(context).languageCode == 'ar',
              ) ??
              l10n.notSet,
          onTap: _pickCountryNow,
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: AppRadii.largeShape,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.birthDateCountryImmutableTitle,
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                l10n.birthDateCountryImmutableBody,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              ValueListenableBuilder<bool>(
                valueListenable: _confirmed,
                builder: (BuildContext context, bool checked, Widget? _) {
                  return CheckboxListTile(
                    value: checked,
                    onChanged: (bool? value) =>
                        _confirmed.value = value ?? false,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    title: Text(
                      l10n.permanentFieldsConfirm,
                      style: theme.textTheme.bodySmall,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _aboutRow(
    ThemeData theme,
    ColorScheme scheme, {
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.largeShape,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          borderRadius: AppRadii.largeShape,
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 19, color: scheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Icon(
              PhosphorIconsRegular.caretLeft,
              size: 14,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  /// A `data:` URL is decoded once, for the preview only.
  Uint8List _dataFromDataUrl(String value) {
    try {
      final int comma = value.indexOf(',');
      if (comma < 0) return Uint8List(0);
      return base64Decode(value.substring(comma + 1));
    } on Object {
      return Uint8List(0);
    }
  }
}
