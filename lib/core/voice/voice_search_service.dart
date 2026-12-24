import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// One recognition locale the device reports, for example `ar_SA`.
class VoiceLocale {
  const VoiceLocale({required this.id, required this.name});

  /// The identifier handed back to the recogniser, e.g. `ar_SA`.
  final String id;

  /// The name the device shows for it, localized by the system.
  final String name;

  /// `ar` for `ar_SA`, `ja` for `ja_JP`.
  String get languageCode {
    final String base = id.split(RegExp('[-_]')).first;
    return base.toLowerCase();
  }

  @override
  bool operator ==(Object other) => other is VoiceLocale && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'VoiceLocale($id)';
}

/// Why a recognition session ended without a result.
enum VoiceErrorKind {
  /// The recogniser heard nothing, or only a too-short sound.
  noSpeech,

  /// The engine needs a network connection for this language.
  noConnection,

  /// The microphone permission was refused in the system prompt.
  permissionDenied,

  /// The engine was busy with another session.
  busy,

  /// This device has no recognition service, or no installed locale.
  unavailable,

  /// Any other engine error.
  other,
}

class VoiceError {
  const VoiceError(this.kind, [this.detail = '']);

  final VoiceErrorKind kind;

  /// The engine's own message, for the hidden diagnostics only.
  final String detail;

  @override
  String toString() => 'VoiceError($kind, $detail)';
}

/// The speech service the voice search sheet talks to.
///
/// The production implementation wraps `speech_to_text`; tests substitute a
/// fake so no real microphone is ever opened.
abstract interface class VoiceEngine {
  bool get isListening;

  /// Prepares the engine and asks for the microphone permission. Returns false
  /// when the service is missing or refused.
  Future<bool> initialize({
    required void Function(VoiceError error) onError,
    required void Function(String status) onStatus,
  });

  Future<bool> get hasPermission;

  /// The recognition locales installed on this device. It asks for no
  /// permission, so it is safe to call when the field is first built.
  Future<List<VoiceLocale>> locales();

  Future<void> listen({
    String? localeId,
    required void Function(double level) onLevel,
    required void Function(String words, bool isFinal) onResult,
    required void Function(String status) onStatus,
    Duration listenFor,
    Duration pauseFor,
  });

  Future<void> stop();

  Future<void> cancel();
}

/// The real engine: Google's recogniser through `speech_to_text`.
class SpeechToTextEngine implements VoiceEngine {
  SpeechToTextEngine([SpeechToText? speech])
    : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<bool> initialize({
    required void Function(VoiceError error) onError,
    required void Function(String status) onStatus,
  }) async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize(
        onError: (SpeechRecognitionError error) =>
            onError(mapSpeechError(error.errorMsg, permanent: error.permanent)),
        onStatus: onStatus,
      );
    } on Object {
      _initialized = false;
    }
    return _initialized;
  }

  @override
  Future<bool> get hasPermission async {
    try {
      return await _speech.hasPermission;
    } on Object {
      return false;
    }
  }

  @override
  Future<List<VoiceLocale>> locales() async {
    try {
      final List<LocaleName> names = await _speech.locales();
      return <VoiceLocale>[
        for (final LocaleName name in names)
          VoiceLocale(id: name.localeId, name: name.name),
      ];
    } on Object {
      return const <VoiceLocale>[];
    }
  }

  @override
  Future<void> listen({
    String? localeId,
    required void Function(double level) onLevel,
    required void Function(String words, bool isFinal) onResult,
    required void Function(String status) onStatus,
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        listenFor: listenFor,
        pauseFor: pauseFor,
      ),
      onSoundLevelChange: onLevel,
      onResult: (SpeechRecognitionResult result) =>
          onResult(result.recognizedWords, result.finalResult),
    );
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } on Object {
      // The session may already be over.
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await _speech.cancel();
    } on Object {
      // The session may already be over.
    }
  }
}

/// Maps one engine error message to the sheet's own vocabulary.
VoiceError mapSpeechError(String message, {bool permanent = false}) {
  final String code = message.toLowerCase();
  if (code.contains('permission')) {
    return VoiceError(VoiceErrorKind.permissionDenied, message);
  }
  if (code.contains('network') ||
      code.contains('server') ||
      code.contains('connection')) {
    return VoiceError(VoiceErrorKind.noConnection, message);
  }
  if (code.contains('busy') || code.contains('too_many')) {
    return VoiceError(VoiceErrorKind.busy, message);
  }
  if (code.contains('no_match') ||
      code.contains('speech_timeout') ||
      code.contains('no_speech')) {
    return VoiceError(VoiceErrorKind.noSpeech, message);
  }
  if (code.contains('language') ||
      code.contains('not_available') ||
      code.contains('recognizer')) {
    return VoiceError(VoiceErrorKind.unavailable, message);
  }
  return VoiceError(VoiceErrorKind.other, message);
}

/// The sound levels the engine reports arrive below zero and above one; this
/// maps them to the pulse's 0..1 range.
double normalizeVoiceLevel(double level) => ((level + 2) / 12).clamp(0.0, 1.0);
