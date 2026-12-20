import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_colors.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/username_checker.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';

/// The one handle field shared by registration, Google completion and the
/// profile username editor: live availability, verified suggestions and the
/// semantic feedback states.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({
    required this.controller,
    required this.onStatusChanged,
    this.focusNode,
    this.initialUsername,
    this.displayNameHint = '',
    this.enabled = true,
    this.autofocus = false,
    this.textInputAction = TextInputAction.next,
    this.nextFocus,
    this.onFieldSubmitted,
    this.label,
    this.showSuggestions = true,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;

  /// Called with the current handle whenever it is verified available, or with
  /// an empty string for any other state. Only an available handle is passed.
  final ValueChanged<String> onStatusChanged;

  /// The account's own current handle: it is always available and never shown
  /// as taken.
  final String? initialUsername;

  /// Used to generate suggestions when the typed text is empty.
  final String displayNameHint;
  final bool enabled;
  final bool autofocus;
  final TextInputAction textInputAction;
  final FocusNode? nextFocus;
  final ValueChanged<String>? onFieldSubmitted;
  final String? label;
  final bool showSuggestions;

  @override
  ConsumerState<UsernameField> createState() => UsernameFieldState();
}

class UsernameFieldState extends ConsumerState<UsernameField> {
  static final UsernameCheckThrottle _throttle = UsernameCheckThrottle();

  final UsernameAvailabilityMachine _machine = UsernameAvailabilityMachine();
  late final String _ownUsername = widget.initialUsername ?? '';
  Timer? _debounce;
  Timer? _throttleTimer;
  bool _disposed = false;

  UsernameAvailability get _state => _machine.state;

  @override
  void initState() {
    super.initState();
    final String initial = normalizeUsername(widget.controller.text);
    if (initial.isNotEmpty &&
        widget.controller.selection.isCollapsed &&
        widget.controller.selection.baseOffset < 0) {
      widget.controller.selection = TextSelection.collapsed(
        offset: widget.controller.text.length,
      );
    }
    final UsernameAvailability state = _machine.begin(
      initial,
      ownUsername: _ownUsername,
    );
    if (state.needsLookup) {
      final int requestId = state.requestId;
      _debounce = Timer(const Duration(milliseconds: 400), () {
        _lookup(state.username, requestId);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _notifyParent());
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _throttleTimer?.cancel();
    super.dispose();
  }

  void _notifyParent() {
    if (_disposed || !mounted) return;
    final UsernameAvailability state = _machine.state;
    widget.onStatusChanged(state.isAvailable ? state.username : '');
  }

  void _publish() {
    if (_disposed || !mounted) return;
    setState(() {});
    _notifyParent();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _throttleTimer?.cancel();
    final String username = normalizeUsername(value);
    final UsernameAvailability state = _machine.begin(
      username,
      ownUsername: _ownUsername,
    );
    if (state.needsLookup) {
      final int requestId = state.requestId;
      _debounce = Timer(const Duration(milliseconds: 400), () {
        _lookup(state.username, requestId);
      });
    }
    _publish();
  }

  Future<void> _lookup(String username, int requestId) async {
    if (_disposed || !mounted) return;
    if (_machine.state.requestId != requestId ||
        _machine.state.username != username ||
        _machine.state.status != UsernameStatus.checking) {
      return;
    }
    if (!_throttle.canCheck) {
      _throttleTimer?.cancel();
      _throttleTimer = Timer(_throttle.wait, () {
        if (_disposed || !mounted) return;
        if (_machine.state.requestId == requestId) _retryLookup();
      });
      return;
    }
    _throttle.record();
    try {
      final bool available = await ref
          .read(authControllerProvider.notifier)
          .checkUsernameAvailable(username);
      if (_disposed || !mounted) return;
      if (!_machine.resolve(requestId, available: available)) return;
      _publish();
      if (!available) {
        unawaited(_loadSuggestions(username, _machine.state.requestId));
      }
    } catch (_) {
      if (_disposed || !mounted) return;
      if (!_machine.fail(requestId)) return;
      _publish();
    }
  }

  void _retryLookup() {
    _debounce?.cancel();
    _throttleTimer?.cancel();
    if (_machine.state.username.isEmpty) return;
    final UsernameAvailability state = _machine.restartLookup();
    _publish();
    unawaited(_lookup(state.username, state.requestId));
  }

  Future<void> _loadSuggestions(String username, int requestId) async {
    if (!widget.showSuggestions || _disposed) return;
    final List<String> candidates = suggestUsernames(
      username,
      widget.displayNameHint,
    );
    final List<String> verified = await verifiedUsernameSuggestions(
      candidates: candidates,
      limit: 3,
      isCurrent: () =>
          !_disposed &&
          mounted &&
          _machine.state.requestId == requestId &&
          _machine.state.username == username &&
          _machine.state.status == UsernameStatus.taken,
      check: (String name) async {
        if (!_throttle.canCheck) return false;
        _throttle.record();
        return ref
            .read(authControllerProvider.notifier)
            .checkUsernameAvailable(name);
      },
    );
    if (_disposed || !mounted || verified.isEmpty) return;
    if (!_machine.setSuggestions(
      username,
      verified,
      requestId: requestId,
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {});
  }

  /// Called by an editor when the server rejected the save because another
  /// account claimed the handle in a race. Shows «مأخوذ» immediately and
  /// starts verifying fresh suggestions.
  void markTaken() {
    final UsernameAvailability state = _machine.markTaken();
    if (state.username.isEmpty) return;
    _debounce?.cancel();
    _throttleTimer?.cancel();
    _publish();
    unawaited(_loadSuggestions(state.username, state.requestId));
  }

  void _pick(String suggestion) {
    final String text = formatUsernameInput(suggestion);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _onChanged(text);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final AppLocalizations l10n = AppLocalizations.of(context);
    final UsernameAvailability state = _state;

    final Color statusColor = switch (state.status) {
      UsernameStatus.available => semantic.success,
      UsernameStatus.taken => scheme.error,
      UsernameStatus.invalid => semantic.warning,
      UsernameStatus.checking =>
        scheme.onSurfaceVariant.withValues(alpha: 0.85),
      UsernameStatus.unknown => scheme.onSurfaceVariant,
      UsernameStatus.empty => scheme.onSurfaceVariant,
    };
    final String statusText = switch (state.status) {
      UsernameStatus.checking => l10n.usernameChecking,
      UsernameStatus.available => l10n.usernameAvailable,
      UsernameStatus.taken => l10n.usernameTaken,
      UsernameStatus.invalid => usernameReasonMessage(l10n, state.reason!),
      UsernameStatus.unknown => l10n.usernameCheckFailed,
      UsernameStatus.empty => '',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AuthTextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          label: widget.label ?? l10n.labelUsername,
          icon: PhosphorIconsRegular.at,
          prefixText: '@',
          textInputAction: widget.textInputAction,
          enabled: widget.enabled,
          nextFocus: widget.nextFocus,
          onChanged: _onChanged,
          onFieldSubmitted: widget.onFieldSubmitted,
          autofillHints: const <String>[AutofillHints.username],
          inputFormatters: <TextInputFormatter>[
            TextInputFormatter.withFunction(
              (TextEditingValue oldValue, TextEditingValue newValue) {
                final String text = formatUsernameInput(newValue.text);
                if (text == newValue.text) return newValue;
                final int offset = newValue.selection.isValid
                    ? math.min(newValue.selection.baseOffset, text.length)
                    : text.length;
                return newValue.copyWith(
                  text: text,
                  selection: TextSelection.collapsed(
                    offset: offset.clamp(0, text.length),
                  ),
                );
              },
            ),
          ],
        ),
        if (state.status != UsernameStatus.empty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.xs,
              top: AppSpacing.xxs,
              bottom: AppSpacing.xxs,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (state.status == UsernameStatus.checking)
                  SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
                  )
                else
                  Icon(
                    switch (state.status) {
                      UsernameStatus.available => PhosphorIconsFill.checkCircle,
                      UsernameStatus.taken => PhosphorIconsFill.xCircle,
                      UsernameStatus.invalid =>
                        PhosphorIconsRegular.warningCircle,
                      UsernameStatus.unknown => PhosphorIconsRegular.cloudSlash,
                      UsernameStatus.empty => PhosphorIconsRegular.circle,
                      UsernameStatus.checking => PhosphorIconsRegular.circle,
                    },
                    size: 15,
                    color: statusColor,
                  ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    statusText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (state.status == UsernameStatus.unknown)
                  TextButton(
                    onPressed: widget.enabled ? _retryLookup : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      textStyle: theme.textTheme.labelSmall,
                    ),
                    child: Text(l10n.retry),
                  ),
              ],
            ),
          ),
        if (state.status == UsernameStatus.taken && state.suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.xs,
              top: AppSpacing.xxs,
              bottom: AppSpacing.xs,
            ),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xxs,
              children: <Widget>[
                for (final String suggestion in state.suggestions.take(3))
                  ActionChip(
                    avatar: Icon(
                      PhosphorIconsRegular.plus,
                      size: 13,
                      color: scheme.primary,
                    ),
                    label: Text(
                      '@$suggestion',
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: scheme.primary.withValues(alpha: 0.08),
                    side: BorderSide(
                      color: scheme.primary.withValues(alpha: 0.28),
                    ),
                    onPressed: widget.enabled ? () => _pick(suggestion) : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
