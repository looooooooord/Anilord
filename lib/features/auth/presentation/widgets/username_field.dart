import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/auth_validators.dart';
import 'package:anilord/features/auth/presentation/username_checker.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_text_field.dart';

/// The handle field shared by registration, Google completion and profile
/// edit: live availability, verified suggestions and the 14-day cooldown
/// rule in one widget.
class UsernameField extends ConsumerStatefulWidget {
  const UsernameField({
    required this.controller,
    required this.onStatusChanged,
    this.focusNode,
    this.initialUsername,
    this.enabled = true,
    this.textInputAction = TextInputAction.next,
    this.nextFocus,
    this.onFieldSubmitted,
    this.label,
    this.showSuggestions = true,
    this.usernameChangedAt,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;

  /// Called with the current handle whenever its status changes. Only a
  /// confirmed «available» handle may be submitted.
  final ValueChanged<String> onStatusChanged;
  final String? initialUsername;
  final bool enabled;
  final TextInputAction textInputAction;
  final FocusNode? nextFocus;
  final ValueChanged<String>? onFieldSubmitted;
  final String? label;
  final bool showSuggestions;

  /// When the handle last changed, for the cooldown message.
  final DateTime? usernameChangedAt;

  @override
  ConsumerState<UsernameField> createState() => _UsernameFieldState();
}

class _UsernameFieldState extends ConsumerState<UsernameField> {
  static final UsernameCheckCache _cache = UsernameCheckCache();
  static final UsernameCheckThrottle _throttle = UsernameCheckThrottle();

  Timer? _debounce;
  int _requestId = 0;
  String _text = '';
  UsernameStatus _status = UsernameStatus.empty;
  String? _reason;
  List<String> _suggestions = const <String>[];
  int _takenCount = 0;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    // A one-tap suggestion writes the controller from the outside; the field
    // must evaluate it exactly as if it had been typed.
    widget.controller.addListener(_onControllerChanged);
    _text = normalizeUsername(widget.controller.text);
    if (_text.isNotEmpty && _text == normalizeUsername(widget.initialUsername ?? '')) {
      // The handle is already this account's own: it is available.
      _status = UsernameStatus.available;
    } else if (_text.isNotEmpty) {
      _evaluate(_text);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    widget.controller.removeListener(_onControllerChanged);
    _debounce?.cancel();
    super.dispose();
  }

  void _onControllerChanged() {
    final String value = normalizeUsername(widget.controller.text);
    if (value == _text) return;
    _onChanged(widget.controller.text);
  }

  bool get _isFree => _status == UsernameStatus.available;

  void _setStatus(
    UsernameStatus status, {
    String? reason,
    List<String>? suggestions,
  }) {
    if (_disposed || !mounted) return;
    setState(() {
      _status = status;
      _reason = reason;
      if (suggestions != null) _suggestions = suggestions;
    });
    widget.onStatusChanged(_isFree ? _text : '');
  }

  void _evaluate(String value) {
    final String username = normalizeUsername(value);
    final String? reason = usernameInvalidReason(username);
    if (username.isEmpty) {
      _setStatus(UsernameStatus.empty);
      return;
    }
    if (reason != null) {
      _setStatus(UsernameStatus.invalid, reason: reason);
      return;
    }
    final bool? cached = _cache.result(username);
    if (cached != null) {
      _takenCount = cached ? 0 : _takenCount + 1;
      _setStatus(
        cached ? UsernameStatus.available : UsernameStatus.taken,
        suggestions: cached ? const <String>[] : _suggestions,
      );
      if (!cached) _loadSuggestions(username);
      return;
    }
    _lookup(username);
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final String username = normalizeUsername(value);
    _text = username;
    _requestId++;
    if (username.isEmpty) {
      _setStatus(UsernameStatus.empty);
      return;
    }
    final String? reason = usernameInvalidReason(username);
    if (reason != null) {
      _setStatus(UsernameStatus.invalid, reason: reason);
      return;
    }
    final bool? cached = _cache.result(username);
    if (cached != null) {
      _takenCount = cached ? 0 : _takenCount + 1;
      _setStatus(
        cached ? UsernameStatus.available : UsernameStatus.taken,
        suggestions: cached ? const <String>[] : _suggestions,
      );
      if (!cached) _loadSuggestions(username);
      return;
    }
    _setStatus(UsernameStatus.checking);
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      _lookup(username);
    });
  }

  Future<void> _lookup(String username) async {
    final int request = ++_requestId;
    // Only the latest request may write a result.
    if (!_throttle.canCheck) {
      final Duration wait = _throttle.wait;
      if (mounted) {
        _setStatus(UsernameStatus.unknown);
        _debounce?.cancel();
        _debounce = Timer(wait, () {
          if (mounted && normalizeUsername(_text) == username) {
            _lookup(username);
          }
        });
      }
      return;
    }
    _throttle.record();
    _setStatus(UsernameStatus.checking);
    try {
      final bool available = await ref
          .read(authControllerProvider.notifier)
          .checkUsernameAvailable(username);
      if (_disposed || request != _requestId) return;
      if (normalizeUsername(_text) != username) return;
      _cache.put(username, available);
      if (available) {
        _takenCount = 0;
        _setStatus(UsernameStatus.available, suggestions: const <String>[]);
      } else {
        _takenCount++;
        _setStatus(UsernameStatus.taken);
        _loadSuggestions(username);
      }
    } catch (_) {
      if (_disposed || request != _requestId) return;
      // A failed lookup is never shown as available.
      _setStatus(UsernameStatus.unknown);
    }
  }

  void _retry() {
    _debounce?.cancel();
    _lookup(normalizeUsername(_text));
  }

  Future<void> _loadSuggestions(String username) async {
    if (!widget.showSuggestions || _takenCount < 2) return;
    final List<String> candidates = suggestUsernames(
      username,
      widget.controller.text,
    );
    final List<String> verified = <String>[];
    for (final String candidate in candidates) {
      final String name = normalizeUsername(candidate);
      bool? cached = _cache.result(name);
      if (cached == null) {
        if (!_throttle.canCheck) break;
        _throttle.record();
        try {
          final bool available = await ref
              .read(authControllerProvider.notifier)
              .checkUsernameAvailable(name);
          _cache.put(name, available);
          cached = available;
        } catch (_) {
          continue;
        }
      }
      if (cached == true && !_disposed) verified.add(name);
      if (verified.length >= 5) break;
    }
    if (!mounted || _disposed || verified.length < 3) return;
    setState(() => _suggestions = verified);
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
    final AppLocalizations l10n = AppLocalizations.of(context);
    final DateTime? nextChange = usernameChangeAllowedAt(
      widget.usernameChangedAt,
    );
    // «متوفر» is green and «مأخوذ» is red everywhere this field appears.
    final Color availableColor = theme.brightness == Brightness.dark
        ? const Color(0xFF5BD68B)
        : const Color(0xFF1E8E4E);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AuthTextField(
          controller: widget.controller,
          focusNode: widget.focusNode,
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
                return newValue.copyWith(
                  text: text,
                  selection: TextSelection.collapsed(offset: text.length),
                );
              },
            ),
          ],
        ),
        if (_status != UsernameStatus.empty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.xs,
              top: AppSpacing.xxs,
              bottom: AppSpacing.xxs,
            ),
            child: Row(
              children: <Widget>[
                if (_status == UsernameStatus.checking)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (_status == UsernameStatus.available)
                  Icon(
                    PhosphorIconsRegular.check,
                    size: 14,
                    color: availableColor,
                  )
                else if (_status == UsernameStatus.unknown)
                  Icon(
                    PhosphorIconsRegular.cloudSlash,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  )
                else
                  Icon(
                    PhosphorIconsRegular.x,
                    size: 14,
                    color: scheme.error,
                  ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    _status == UsernameStatus.checking
                        ? l10n.usernameChecking
                        : _status == UsernameStatus.available
                            ? l10n.usernameAvailable
                            : _status == UsernameStatus.unknown
                                ? l10n.usernameCheckFailed
                                : (_reason != null
                                    ? usernameReasonMessage(l10n, _reason!)
                                    : l10n.usernameTaken),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _status == UsernameStatus.available
                          ? availableColor
                          : _status == UsernameStatus.unknown
                              ? scheme.onSurfaceVariant
                              : scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_status == UsernameStatus.unknown)
                  TextButton(
                    onPressed: _retry,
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
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.xs,
              bottom: AppSpacing.sm,
            ),
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xxs,
              children: <Widget>[
                for (final String suggestion in _suggestions)
                  ActionChip(
                    label: Text(
                      '@$suggestion',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: scheme.primary.withValues(alpha: 0.1),
                    side: BorderSide(
                      color: scheme.primary.withValues(alpha: 0.35),
                    ),
                    onPressed: widget.enabled ? () => _pick(suggestion) : null,
                  ),
              ],
            ),
          ),
        if (nextChange != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.xs,
              bottom: AppSpacing.xs,
            ),
            child: Text(
              l10n.authErrorUsernameCooldown(
                MaterialLocalizations.of(context)
                    .formatShortDate(nextChange),
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
