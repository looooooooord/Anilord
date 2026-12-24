import 'package:anilord/core/voice/voice_search_service.dart';

/// A speech engine with no microphone: the test drives every callback.
class FakeVoiceEngine implements VoiceEngine {
  FakeVoiceEngine({
    this.localesValue = const <VoiceLocale>[
      VoiceLocale(id: 'ar_SA', name: 'العربية (السعودية)'),
      VoiceLocale(id: 'en_US', name: 'English (United States)'),
      VoiceLocale(id: 'ja_JP', name: '日本語 (日本)'),
    ],
    this.permission = true,
    this.initializeResult = true,
    this.listenThrows = false,
  });

  List<VoiceLocale> localesValue;
  bool permission;
  bool initializeResult;
  bool listenThrows;

  bool listening = false;
  bool initialized = false;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  int initializeCalls = 0;
  String? lastLocaleId;

  void Function(double level)? onLevel;
  void Function(String words, bool isFinal)? onResult;
  void Function(String status)? onStatus;
  void Function(VoiceError error)? onError;

  @override
  bool get isListening => listening;

  @override
  Future<bool> initialize({
    required void Function(VoiceError error) onError,
    required void Function(String status) onStatus,
  }) async {
    initializeCalls++;
    this.onError = onError;
    this.onStatus = onStatus;
    initialized = initializeResult;
    return initializeResult;
  }

  @override
  Future<bool> get hasPermission async => permission;

  @override
  Future<List<VoiceLocale>> locales() async => localesValue;

  @override
  Future<void> listen({
    String? localeId,
    required void Function(double level) onLevel,
    required void Function(String words, bool isFinal) onResult,
    required void Function(String status) onStatus,
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    if (listenThrows) throw StateError('busy');
    listenCalls++;
    lastLocaleId = localeId;
    listening = true;
    this.onLevel = onLevel;
    this.onResult = onResult;
    this.onStatus = onStatus;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    listening = false;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    listening = false;
  }

  void emitLevel(double level) => onLevel?.call(level);

  void emitResult(String words, {bool isFinal = false}) =>
      onResult?.call(words, isFinal);

  void emitStatus(String status) => onStatus?.call(status);

  void emitError(VoiceError error) => onError?.call(error);
}
