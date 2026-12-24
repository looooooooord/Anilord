import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/support/arabic_text.dart';
import 'package:anilord/core/system/app_permissions.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:avatar_glow/avatar_glow.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the voice search sheet and returns the recognised text, or null when
/// the person cancelled. The caller puts the text in its field; the sheet never
/// focuses anything.
Future<String?> showVoiceSearchSheet(BuildContext context) {
  return AppSheets.raw<String>(
    context,
    builder: (BuildContext sheetContext) => const VoiceSearchSheet(),
  );
}

/// The transcript as it enters a search field: Arabic goes through the shared
/// Arabic normalisation used by search, every other language is passed as it
/// is, trimmed.
String normalizeVoiceTranscript(String text, VoiceLocale? locale) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) return '';
  if (locale != null && locale.languageCode == 'ar') {
    return normalizeArabicText(trimmed).trim();
  }
  return trimmed;
}

/// The steps a voice search goes through.
enum VoicePhase { initializing, rationale, listening, processing, error }

/// The compact floating sheet of the voice search.
class VoiceSearchSheet extends ConsumerStatefulWidget {
  const VoiceSearchSheet({super.key});

  @override
  ConsumerState<VoiceSearchSheet> createState() => _VoiceSearchSheetState();
}

class _VoiceSearchSheetState extends ConsumerState<VoiceSearchSheet> {
  VoicePhase _phase = VoicePhase.initializing;
  VoiceErrorKind? _error;
  String _partial = '';
  List<VoiceLocale> _locales = const <VoiceLocale>[];
  VoiceLocale? _locale;
  bool _showAllLanguages = false;
  String _languageQuery = '';
  int _denials = 0;

  /// The live sound level, smoothed. Only the pulse listens to it, so a level
  /// update never rebuilds the rest of the sheet.
  final ValueNotifier<double> _level = ValueNotifier<double>(0);
  final TextEditingController _languageSearch = TextEditingController();

  /// Kept in a field: dispose cannot read a provider, and the recogniser must
  /// still be cancelled there.
  late final VoiceEngine _engine = ref.read(voiceEngineProvider);

  Timer? _watchdog;
  Timer? _finalWait;
  AppLifecycleListener? _lifecycle;

  /// Guards against a second start while one is running, and against two
  /// closes.
  int _run = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _abandon, onPause: _abandon);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_begin());
    });
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _finalWait?.cancel();
    _lifecycle?.dispose();
    _languageSearch.dispose();
    _level.dispose();
    if (!_closing) {
      // The sheet is gone (back, outside tap, navigation): the recogniser must
      // not keep the microphone open.
      unawaited(_engine.cancel());
    }
    super.dispose();
  }

  AppLocalizations get _l10n => AppLocalizations.of(context);

  /// Leaving the app stops the session and closes the sheet cleanly.
  void _abandon() {
    if (_closing || !mounted) return;
    _closing = true;
    unawaited(_engine.cancel());
    _pop(null);
  }

  void _pop(String? text) {
    if (!mounted) return;
    final NavigatorState navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop<String>(text);
  }

  Future<List<VoiceLocale>> _installedLocales() async {
    if (_locales.isNotEmpty) return _locales;
    try {
      _locales = await ref.read(voiceLocalesProvider.future);
    } on Object {
      _locales = const <VoiceLocale>[];
    }
    return _locales;
  }

  Future<void> _begin() async {
    final int run = ++_run;
    _watchdog?.cancel();
    _finalWait?.cancel();
    setState(() {
      _phase = VoicePhase.initializing;
      _error = null;
      _partial = '';
      _level.value = 0;
    });

    final List<VoiceLocale> locales = await _installedLocales();
    if (!mounted || run != _run) return;
    if (locales.isEmpty) {
      _fail(VoiceErrorKind.unavailable);
      return;
    }

    // The permission is asked here, at the first tap, and only after a short
    // rationale. A permanent refusal is not asked again.
    final VoiceEngine engine = _engine;
    final bool permitted = await engine.hasPermission;
    if (!mounted || run != _run) return;
    if (!permitted) {
      // Two refusals count as a permanent refusal: the sheet stops asking and
      // points at the app settings instead.
      if (_denials >= 2) {
        _fail(VoiceErrorKind.permissionDenied);
        return;
      }
      // The rationale comes once, before the system prompt.
      if (_denials == 0) {
        setState(() => _phase = VoicePhase.rationale);
        return;
      }
    }
    await _listen(run);
  }

  Future<void> _listen(int run) async {
    final VoiceEngine engine = _engine;
    final Locale appLocale = Localizations.localeOf(context);
    final List<VoiceLocale> locales = _locales;
    final VoiceLocale? locale = resolveVoiceLocale(
      locales: locales,
      preferredId: ref.read(voiceLocalePreferenceProvider),
      appLanguageCode: appLocale.languageCode,
      deviceLocaleId: _deviceLocaleId(),
    );
    if (locale == null) {
      _fail(VoiceErrorKind.unavailable);
      return;
    }
    _locale = locale;

    setState(() {
      _phase = VoicePhase.initializing;
      _error = null;
    });

    final bool ready = await engine.initialize(
      onError: (VoiceError error) {
        if (mounted && !_closing) _onEngineError(error);
      },
      onStatus: _onStatus,
    );
    if (!mounted || run != _run) return;
    if (!ready) {
      final bool permitted = await engine.hasPermission;
      if (!mounted || run != _run) return;
      if (!permitted) _denials++;
      _fail(
        permitted
            ? VoiceErrorKind.unavailable
            : VoiceErrorKind.permissionDenied,
      );
      return;
    }

    try {
      await engine.listen(
        localeId: locale.id,
        onLevel: _onLevel,
        onResult: _onResult,
        onStatus: _onStatus,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      );
    } on Object {
      if (mounted && run == _run) _fail(VoiceErrorKind.busy);
      return;
    }
    if (!mounted || run != _run) return;

    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _phase = VoicePhase.listening;
      _partial = '';
    });
    // Nothing heard at all: the session stops instead of holding the
    // microphone open for the whole listen window.
    _watchdog = Timer(const Duration(seconds: 9), () {
      if (!mounted || _phase != VoicePhase.listening) return;
      if (_partial.trim().isEmpty) {
        unawaited(_stopAndFinish(emptyIsNoSpeech: true));
      }
    });
  }

  String? _deviceLocaleId() {
    final Locale device = WidgetsBinding.instance.platformDispatcher.locale;
    if (device.countryCode == null || device.countryCode!.isEmpty) {
      return device.languageCode;
    }
    return '${device.languageCode}_${device.countryCode}';
  }

  void _onLevel(double raw) {
    if (!mounted) return;
    final double next = normalizeVoiceLevel(raw);
    // Smoothing keeps the pulse calm; the rate is limited to about one value
    // per two frames.
    final double previous = _level.value;
    _level.value = previous + (next - previous) * 0.35;
  }

  void _onResult(String words, bool isFinal) {
    if (!mounted || _closing) return;
    final String text = words.trim();
    if (text.isNotEmpty) {
      _watchdog?.cancel();
      setState(() => _partial = text);
    }
    if (isFinal) {
      unawaited(_finish(text));
    }
  }

  void _onStatus(String status) {
    if (!mounted || _closing) return;
    if (status != 'done' && status != 'notListening') return;
    if (_phase != VoicePhase.listening && _phase != VoicePhase.processing) {
      return;
    }
    unawaited(_finish(_partial));
  }

  void _onEngineError(VoiceError error) {
    if (error.kind == VoiceErrorKind.permissionDenied) _denials++;
    _fail(error.kind);
  }

  void _fail(VoiceErrorKind kind) {
    _watchdog?.cancel();
    _finalWait?.cancel();
    _run++;
    unawaited(_engine.cancel());
    if (!mounted) return;
    setState(() {
      _phase = VoicePhase.error;
      _error = kind;
      _level.value = 0;
    });
  }

  /// The «إنهاء» action: the engine sends its final result shortly after the
  /// stop, and the sheet closes with whatever was heard.
  Future<void> _stopAndFinish({bool emptyIsNoSpeech = false}) async {
    if (_closing) return;
    if (_phase != VoicePhase.listening) {
      if (emptyIsNoSpeech) _fail(VoiceErrorKind.noSpeech);
      return;
    }
    _watchdog?.cancel();
    setState(() => _phase = VoicePhase.processing);
    await _engine.stop();
    if (!mounted) return;
    _finalWait?.cancel();
    _finalWait = Timer(
      const Duration(milliseconds: 1600),
      () => unawaited(_finish(_partial)),
    );
  }

  Future<void> _finish(String words) async {
    if (_closing) return;
    final String text = normalizeVoiceTranscript(words, _locale);
    if (text.isEmpty) {
      _fail(VoiceErrorKind.noSpeech);
      return;
    }
    _closing = true;
    _watchdog?.cancel();
    _finalWait?.cancel();
    _run++;
    unawaited(HapticFeedback.selectionClick());
    if (mounted) setState(() => _phase = VoicePhase.processing);
    await _engine.stop();
    if (!mounted) return;
    _pop(text);
  }

  void _cancel() {
    if (_closing) return;
    _closing = true;
    _watchdog?.cancel();
    _finalWait?.cancel();
    _run++;
    unawaited(_engine.cancel());
    _pop(null);
  }

  Future<void> _selectLocale(VoiceLocale? locale) async {
    await ref.read(voiceLocalePreferenceProvider.notifier).select(locale?.id);
    if (!mounted) return;
    setState(() {
      _showAllLanguages = false;
      _languageQuery = '';
      _locale = locale;
    });
    // Changing the language restarts the recogniser cleanly.
    await _engine.cancel();
    if (!mounted) return;
    unawaited(_begin());
  }

  Future<void> _openAppSettings() async {
    _closing = true;
    await const AppPermissions().openAppSettings();
    if (mounted) _pop(null);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = _l10n;
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.voiceSearch,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(
                  width: AppSizes.touchTarget,
                  height: AppSizes.touchTarget,
                  child: IconButton(
                    onPressed: _cancel,
                    tooltip: l10n.voiceCancel,
                    icon: Icon(
                      AppIcons.x,
                      size: AppSizes.iconMedium,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            _micBlock(theme, scheme, l10n, reduceMotion),
            const SizedBox(height: AppSpacing.md),
            _statusText(theme, scheme, l10n),
            if (_partial.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _partial,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
            ],
            if (_phase == VoicePhase.error) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _errorActions(l10n, theme),
            ] else if (_phase == VoicePhase.rationale) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _rationaleActions(l10n),
            ],
            if (_phase != VoicePhase.error &&
                _phase != VoicePhase.rationale) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _languageRow(l10n, theme),
              if (_showAllLanguages) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                _allLanguages(l10n, theme, scheme),
              ],
              const SizedBox(height: AppSpacing.md),
              _actions(l10n),
            ],
          ],
        ),
      ),
    );
  }

  Widget _micBlock(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
    bool reduceMotion,
  ) {
    final bool active = _phase == VoicePhase.listening;
    final Color accent = active
        ? scheme.primary
        : scheme.onSurfaceVariant.withValues(alpha: 0.55);
    return Center(
      child: Semantics(
        liveRegion: true,
        label: _partial.isEmpty ? l10n.voiceListeningIndicator : _partial,
        child: VoicePulse(
          level: _level,
          active: active,
          color: accent,
          reduceMotion: reduceMotion,
          child: Icon(
            active ? AppIcons.microphone : AppIcons.microphoneSlash,
            size: 28,
            color: accent,
          ),
        ),
      ),
    );
  }

  Widget _statusText(
    ThemeData theme,
    ColorScheme scheme,
    AppLocalizations l10n,
  ) {
    final String text = switch (_phase) {
      VoicePhase.initializing => l10n.voiceInitializing,
      VoicePhase.rationale => l10n.voicePermissionRationale,
      VoicePhase.listening => l10n.voiceListeningNow,
      VoicePhase.processing => l10n.voiceProcessing,
      VoicePhase.error => _errorText(l10n),
    };
    final bool emphasize = _phase == VoicePhase.listening;
    return Text(
      text,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: theme.textTheme.titleSmall?.copyWith(
        color: emphasize ? scheme.primary : scheme.onSurfaceVariant,
        fontWeight: emphasize ? FontWeight.w600 : FontWeight.w500,
        height: 1.45,
      ),
    );
  }

  String _errorText(AppLocalizations l10n) {
    return switch (_error) {
      VoiceErrorKind.noSpeech => l10n.voiceNoSpeechDetected,
      VoiceErrorKind.noConnection => l10n.voiceNoInternet,
      VoiceErrorKind.permissionDenied =>
        _denials > 1 ? l10n.voicePermanentlyDenied : l10n.voicePermissionDenied,
      VoiceErrorKind.unavailable =>
        _locales.isEmpty ? l10n.voiceNoLocales : l10n.voiceNoSpeechService,
      VoiceErrorKind.busy => l10n.voiceBusy,
      VoiceErrorKind.other || null => l10n.voiceRecognitionError,
    };
  }

  /// The rationale is shown before the system prompt; this is the one action
  /// that asks for the permission, at the moment of the first tap.
  Widget _rationaleActions(AppLocalizations l10n) {
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton(
            onPressed: _cancel,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonHeight),
            ),
            child: Text(l10n.cancel),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: FilledButton(
            onPressed: () => unawaited(_listen(++_run)),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonHeight),
            ),
            child: Text(l10n.voiceContinue),
          ),
        ),
      ],
    );
  }

  Widget _errorActions(AppLocalizations l10n, ThemeData theme) {
    final bool permission = _error == VoiceErrorKind.permissionDenied;
    final bool permanently = permission && _denials > 1;
    final bool retryable = !permanently && _error != VoiceErrorKind.unavailable;
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton(
            onPressed: _cancel,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonHeight),
            ),
            child: Text(l10n.voiceClose),
          ),
        ),
        if (permanently) ...<Widget>[
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: FilledButton(
              onPressed: _openAppSettings,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.buttonHeight),
              ),
              child: Text(l10n.voiceOpenSettings),
            ),
          ),
        ] else if (retryable) ...<Widget>[
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: FilledButton(
              onPressed: () => unawaited(_begin()),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.buttonHeight),
              ),
              child: Text(l10n.voiceRetry),
            ),
          ),
        ],
      ],
    );
  }

  Widget _languageRow(AppLocalizations l10n, ThemeData theme) {
    final List<VoiceLocale> all = _locales;
    final String appLanguageCode = Localizations.localeOf(context).languageCode;
    final String? preferred = ref.watch(voiceLocalePreferenceProvider);
    final List<VoiceLocale> short = sensibleVoiceLocales(
      all,
      appLanguageCode: appLanguageCode,
    );
    final String selectedLabel = preferred == null
        ? l10n.voiceLanguageApp
        : (_locale?.name ?? preferred);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.voiceLanguageTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            AppFieldChip(
              label: l10n.voiceLanguageApp,
              selected: preferred == null,
              onSelected: (_) => unawaited(_selectLocale(null)),
            ),
            for (final VoiceLocale locale in short)
              AppFieldChip(
                label: locale.name,
                selected:
                    preferred != null &&
                    _locale?.languageCode == locale.languageCode,
                onSelected: (_) => unawaited(_selectLocale(locale)),
              ),
            AppFieldChip(
              label: l10n.voiceLanguageMore,
              selected: _showAllLanguages,
              onSelected: (bool value) {
                if (!value) return;
                setState(() => _showAllLanguages = true);
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          selectedLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _allLanguages(
    AppLocalizations l10n,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final String needle = _languageQuery.trim().toLowerCase();
    final List<VoiceLocale> items = <VoiceLocale>[
      for (final VoiceLocale locale in _locales)
        if (needle.isEmpty ||
            locale.name.toLowerCase().contains(needle) ||
            locale.id.toLowerCase().contains(needle))
          locale,
    ];
    final String? preferred = ref.watch(voiceLocalePreferenceProvider);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: AppRadii.largeShape,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: TextField(
              controller: _languageSearch,
              onChanged: (String value) =>
                  setState(() => _languageQuery = value),
              textInputAction: TextInputAction.search,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.voiceLanguageSearch,
                prefixIcon: Icon(
                  AppIcons.magnifyingGlass,
                  size: AppSizes.iconMedium,
                  color: scheme.onSurfaceVariant,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                l10n.voiceLanguageEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                shrinkWrap: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: items.length,
                itemBuilder: (BuildContext context, int index) {
                  final VoiceLocale locale = items[index];
                  final bool selected =
                      preferred != null && preferred == locale.id;
                  return InkWell(
                    onTap: () => unawaited(_selectLocale(locale)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: AppSizes.touchTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          AppSpacing.md,
                          AppSpacing.xs,
                          AppSpacing.md,
                          AppSpacing.xs,
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                locale.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            if (selected)
                              Icon(
                                AppIcons.check,
                                size: AppSizes.iconMedium,
                                color: scheme.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions(AppLocalizations l10n) {
    final bool busy = _phase == VoicePhase.listening;
    return Row(
      children: <Widget>[
        Expanded(
          child: OutlinedButton(
            onPressed: _cancel,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonHeight),
            ),
            child: Text(l10n.cancel),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: FilledButton.icon(
            onPressed: busy ? () => unawaited(_stopAndFinish()) : null,
            icon: const Icon(AppIcons.stopCircle, size: AppSizes.iconSmall),
            label: Text(l10n.voiceStop),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, AppSizes.buttonHeight),
            ),
          ),
        ),
      ],
    );
  }
}

/// The animated microphone with concentric rings that react to the sound level.
///
/// The rings come from the app's existing `avatar_glow` package. Only this
/// widget listens to the level, so a sound level update repaints the rings and
/// never rebuilds the sheet around them.
class VoicePulse extends StatefulWidget {
  const VoicePulse({
    required this.level,
    required this.active,
    required this.color,
    required this.reduceMotion,
    required this.child,
    super.key,
  });

  final ValueListenable<double> level;
  final bool active;
  final Color color;
  final bool reduceMotion;
  final Widget child;

  @override
  State<VoicePulse> createState() => _VoicePulseState();
}

class _VoicePulseState extends State<VoicePulse> {
  @override
  Widget build(BuildContext context) {
    const double diameter = AppSizes.touchTarget * 1.6;
    return SizedBox(
      width: diameter + AppSpacing.xl,
      height: diameter + AppSpacing.xl,
      child: Center(
        child: ValueListenableBuilder<double>(
          valueListenable: widget.level,
          builder: (BuildContext context, double level, Widget? child) {
            // Louder sound: wider rings that pulse a little faster. With no
            // level reported the calm default animation stays.
            final double radius = 1.35 + level * 0.5;
            final Duration duration = widget.reduceMotion || !widget.active
                ? Duration.zero
                : Duration(
                    milliseconds: (2200 - level * 900).round().clamp(900, 2200),
                  );
            final Widget glow = widget.reduceMotion || !widget.active
                ? SizedBox(
                    width: diameter,
                    height: diameter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.color.withValues(alpha: 0.12),
                      ),
                    ),
                  )
                : AvatarGlow(
                    animate: true,
                    repeat: true,
                    duration: duration,
                    glowCount: 3,
                    glowRadiusFactor: radius,
                    glowColor: widget.color.withValues(
                      alpha: AppMotion.sheetBarrierAlpha,
                    ),
                    child: const SizedBox(width: diameter, height: diameter),
                  );
            return SizedBox(
              width: diameter + AppSpacing.xl,
              height: diameter + AppSpacing.xl,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  glow,
                  Container(
                    width: diameter,
                    height: diameter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: 0.14),
                      border: Border.all(
                        color: widget.color.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Center(child: child),
                  ),
                ],
              ),
            );
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// A compact selectable chip with a 48 dp touch target, used by the language
/// row inside the voice sheet.
class AppFieldChip extends StatelessWidget {
  const AppFieldChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? scheme.primary.withValues(
                alpha: theme.brightness == Brightness.dark ? 0.24 : 0.12,
              )
            : scheme.surfaceContainerHighest,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelected(!selected),
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.touchTarget),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.md,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: selected ? scheme.primary : scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
