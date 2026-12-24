import 'dart:async';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceSearchButton extends StatefulWidget {
  const VoiceSearchButton({
    required this.controller,
    required this.onText,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onText;

  @override
  State<VoiceSearchButton> createState() => _VoiceSearchButtonState();
}

enum _VoiceState { idle, listening, denied, unavailable }

class _VoiceSearchButtonState extends State<VoiceSearchButton> {
  final SpeechToText _speech = SpeechToText();
  _VoiceState _state = _VoiceState.idle;
  double _level = 0.0;
  bool _initialized = false;
  bool _notifiedUnavailable = false;

  @override
  void dispose() {
    _speech.cancel();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_state == _VoiceState.listening) {
      await _speech.stop();
      if (mounted) setState(() => _state = _VoiceState.idle);
      return;
    }
    if (_state == _VoiceState.unavailable) {
      _showMessage(AppLocalizations.of(context).voiceNoSpeechService);
      return;
    }
    if (!_initialized) {
      bool ok = false;
      try {
        ok = await _speech.initialize(
          onError: (SpeechRecognitionError error) {
            if (!mounted) return;
            if (error.errorMsg.contains('permission')) {
              setState(() => _state = _VoiceState.denied);
            } else if (error.errorMsg.contains('network')) {
              _showMessage(AppLocalizations.of(context).voiceNoInternet);
              setState(() => _state = _VoiceState.idle);
            } else {
              _showMessage(AppLocalizations.of(context).voiceRecognitionError);
              setState(() => _state = _VoiceState.idle);
            }
          },
          onStatus: (String status) {
            if (!mounted) return;
            if (status == 'done' || status == 'notListening') {
              if (_state == _VoiceState.listening) {
                setState(() => _state = _VoiceState.idle);
              }
            }
          },
        );
      } on Object {
        ok = false;
      }
      _initialized = true;
      if (!ok) {
        if (mounted) {
          setState(() => _state = _VoiceState.unavailable);
          if (!_notifiedUnavailable) {
            _notifiedUnavailable = true;
            _showMessage(AppLocalizations.of(context).voiceNoSpeechService);
          }
        }
        return;
      }
    }

    final bool permitted = await _speech.hasPermission;
    if (!mounted) return;
    if (!permitted) {
      setState(() => _state = _VoiceState.denied);
      _showPermissionSheet();
      return;
    }

    final Locale appLocale = Localizations.localeOf(context);
    final String requested = appLocale.languageCode == 'ar' ? 'ar_SA' : 'en_US';
    String? localeId;
    try {
      final List<LocaleName> locales = await _speech.locales();
      localeId = locales.any(
            (LocaleName l) => l.localeId.toLowerCase().startsWith(
              appLocale.languageCode.toLowerCase(),
            ),
          )
          ? requested
          : null;
    } on Object {
      localeId = requested;
    }

    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
        ),
        onSoundLevelChange: (double level) {
          if (!mounted) return;
          setState(() => _level = level.clamp(0.0, 1.0));
        },
        onResult: (SpeechRecognitionResult result) {
          if (!mounted) return;
          final String text = result.recognizedWords.trim();
          if (text.isNotEmpty) {
            widget.controller.text = text;
            widget.controller.selection = TextSelection.collapsed(
              offset: text.length,
            );
            widget.onText(text);
          }
          if (result.finalResult) {
            _speech.stop();
            if (mounted) setState(() => _state = _VoiceState.idle);
          }
        },
      );
      if (mounted) setState(() => _state = _VoiceState.listening);
    } on Object {
      if (mounted) {
        setState(() => _state = _VoiceState.idle);
        _showMessage(AppLocalizations.of(context).voiceBusy);
      }
    }
  }

  void _showPermissionSheet() {
    final AppLocalizations l10n = AppLocalizations.of(context);
    AppSheets.raw<void>(
      context,
      builder: (BuildContext ctx) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              l10n.voicePermissionDenied,
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.buttonHeight),
              ),
              child: Text(l10n.voiceOpenSettings),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final bool listening = _state == _VoiceState.listening;
    final Color color = listening
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final double scale = listening ? 1.0 + _level * 0.25 : 1.0;

    return Semantics(
      label: AppLocalizations.of(context).voiceSearch,
      button: true,
      child: SizedBox(
        width: AppSizes.touchTarget,
        height: AppSizes.touchTarget,
        child: IconButton(
          onPressed: _toggle,
          icon: Transform.scale(
            scale: scale,
            child: Icon(
              listening ? AppIcons.microphoneSlash : AppIcons.microphone,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
