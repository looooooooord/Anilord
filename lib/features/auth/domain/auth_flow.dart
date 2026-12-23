/// Pure decisions shared by registration, Google sign-in, profile completion
/// and the session listener. No Firebase or Flutter dependency so every
/// branch is unit-testable.
abstract final class AuthFlowPolicy {
  static const int maxDisplayNameLength = 30;
  static const String legacyAvatarKey = 'avatarUrl';

  static const List<String> minimalProfileKeys = <String>[
    'displayName',
    'username',
    'email',
    'providers',
    'syncEnabled',
    'profileComplete',
  ];

  static String clipDisplayName(String raw) {
    final String trimmed = raw.trim();
    return trimmed.length > maxDisplayNameLength
        ? trimmed.substring(0, maxDisplayNameLength)
        : trimmed;
  }

  /// A missing profile document is never complete.
  static bool profileCompleteOf(Map<String, dynamic>? data) {
    if (data == null) return false;
    final Object? value = data['profileComplete'];
    return value is bool ? value : true;
  }

  /// A signed-in account without a profile document gets the minimal
  /// incomplete document the create rule accepts.
  static bool needsMinimalProfile(Map<String, dynamic>? data) => data == null;

  /// A retry of registration may continue only when the existing account
  /// still has no completed profile; a complete account stays "in use".
  static bool shouldResumeRegistration(Map<String, dynamic>? existingProfile) =>
      existingProfile == null || existingProfile['profileComplete'] != true;

  /// An Auth account created in this attempt may be removed after a failed
  /// bootstrap only when no profile document exists. An account that existed
  /// before the attempt is never deleted.
  static bool shouldCleanupAuthUserAfterBootstrap({
    required bool createdThisAttempt,
    required bool profileExists,
  }) => createdThisAttempt && !profileExists;

  static bool hasLegacyAvatar(Map<String, dynamic>? data) =>
      data != null && data.containsKey(legacyAvatarKey);

  static String? legacyAvatarValue(Map<String, dynamic>? data) {
    final Object? value = data?[legacyAvatarKey];
    if (value is String && value.isNotEmpty) return value;
    return null;
  }

  /// The exact fields (without timestamps) of the minimal profile document.
  static Map<String, Object?> minimalProfileFields({
    required String displayName,
    required String email,
    required List<String> providers,
  }) => <String, Object?>{
    'displayName': clipDisplayName(displayName),
    'username': '',
    'email': email,
    'providers': providers.isEmpty ? <String>['google'] : providers,
    'syncEnabled': true,
    'profileComplete': false,
  };
}

/// Bounded exponential-like delays for background retries of the unknown
/// profile state.
class ProfileRetryBackoff {
  const ProfileRetryBackoff({
    this.delays = const <Duration>[
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 60),
    ],
  });

  final List<Duration> delays;

  Duration delayFor(int attempt) {
    if (delays.isEmpty) return const Duration(seconds: 2);
    final int index = attempt < 0 ? 0 : (attempt >= delays.length ? delays.length - 1 : attempt);
    return delays[index];
  }
}
