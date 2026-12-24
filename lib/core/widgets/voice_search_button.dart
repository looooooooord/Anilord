import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/navigation/focus_policy.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/voice/voice_search_providers.dart';
import 'package:anilord/core/voice/voice_search_service.dart';
import 'package:anilord/core/voice/voice_search_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The one fixed slot at the end of a search field.
///
/// It shows exactly one of three things — the microphone while the field is
/// empty, the clear action while it has text, the listening dot while a voice
/// session runs — and its size never changes, so the text and the icons never
/// shift when the state changes. The microphone is absent when the device has
/// no speech recognition service.
class VoiceSearchSlot extends ConsumerStatefulWidget {
  const VoiceSearchSlot({
    required this.controller,
    required this.onText,
    required this.onClear,
    required this.clearTooltip,
    super.key,
  });

  final TextEditingController controller;

  /// Called with the recognised text. Never focuses the field.
  final ValueChanged<String> onText;

  final VoidCallback onClear;
  final String clearTooltip;

  @override
  ConsumerState<VoiceSearchSlot> createState() => _VoiceSearchSlotState();
}

class _VoiceSearchSlotState extends ConsumerState<VoiceSearchSlot> {
  bool _listening = false;
  bool _opening = false;

  Future<void> _open() async {
    // A second tap while the sheet opens does not open a second sheet.
    if (_opening) return;
    _opening = true;
    _listening = true;
    AppFocusPolicy.dismissKeyboard();
    if (mounted) setState(() {});
    String? text;
    try {
      text = await showVoiceSearchSheet(context);
    } finally {
      _opening = false;
      _listening = false;
      if (mounted) setState(() {});
    }
    if (!mounted || text == null || text.isEmpty) return;
    // The text goes in the field, the field stays unfocused, and the search
    // runs once with its normal progressive states.
    widget.controller.text = text;
    widget.controller.selection = TextSelection.collapsed(offset: text.length);
    AppFocusPolicy.dismissKeyboard();
    widget.onText(text);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<VoiceLocale>> locales = ref.watch(
      voiceLocalesProvider,
    );
    final bool hasService = locales.asData?.value.isNotEmpty ?? false;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (BuildContext context, TextEditingValue value, Widget? _) {
        final bool hasText = value.text.trim().isNotEmpty;
        final Widget content;
        if (_listening) {
          content = const _ListeningDot(key: ValueKey<String>('listening'));
        } else if (hasText) {
          content = SizedBox(
            key: const ValueKey<String>('clear'),
            width: AppSizes.touchTarget,
            height: AppSizes.touchTarget,
            child: IconButton(
              onPressed: widget.onClear,
              tooltip: widget.clearTooltip,
              icon: Icon(
                AppIcons.xCircle,
                size: AppSizes.iconMedium,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );
        } else if (hasService) {
          content = SizedBox(
            key: const ValueKey<String>('microphone'),
            width: AppSizes.touchTarget,
            height: AppSizes.touchTarget,
            child: Semantics(
              label: l10n.voiceSearch,
              button: true,
              child: IconButton(
                onPressed: () => unawaited(_open()),
                tooltip: l10n.voiceSearch,
                icon: Icon(
                  AppIcons.microphone,
                  size: AppSizes.iconMedium,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        } else {
          content = const SizedBox(
            key: ValueKey<String>('empty'),
            width: AppSizes.touchTarget,
            height: AppSizes.touchTarget,
          );
        }

        return SizedBox(
          key: const ValueKey<String>('voice-slot'),
          width: AppSizes.touchTarget,
          height: AppSizes.touchTarget,
          child: AnimatedSwitcher(
            duration: AppDurations.fast,
            switchInCurve: AppCurves.standard,
            switchOutCurve: AppCurves.standard,
            transitionBuilder: (Widget child, Animation<double> animation) {
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.9, end: 1).animate(animation),
                  child: child,
                ),
              );
            },
            child: content,
          ),
        );
      },
    );
  }
}

/// The small indicator that fills the slot while the sheet is listening.
class _ListeningDot extends StatelessWidget {
  const _ListeningDot({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: AppSizes.touchTarget,
      height: AppSizes.touchTarget,
      child: Center(
        child: Semantics(
          label: AppLocalizations.of(context).voiceListeningIndicator,
          liveRegion: true,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primary.withValues(alpha: 0.16),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.5)),
            ),
            child: Icon(
              AppIcons.microphone,
              size: AppSizes.iconSmall,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}
