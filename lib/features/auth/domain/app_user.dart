import 'package:flutter/foundation.dart';

/// The person using the app: a registered account or a guest.
@immutable
class AppUser {
  const AppUser({
    required this.id,
    required this.displayName,
    this.username,
    this.email,
    this.avatarUrl,
    this.isGuest = false,
    this.age,
    this.birthDate,
    this.countryCode,
    this.preferredLanguage,
    this.joinedAt,
    this.usernameChangedAt,
    this.displayNameChangedAt,
    this.providers = const <String>[],
    this.syncEnabled = true,
    this.emailVerified = true,
    this.profileComplete = true,
    this.profileKnown = true,
    this.deletionPending = false,
  });

  /// The guest session. Guests can use the whole app and upgrade later.
  const AppUser.guest()
    : id = 'guest',
      displayName = '',
      username = null,
      email = null,
      avatarUrl = null,
      isGuest = true,
      age = null,
      birthDate = null,
      countryCode = null,
      preferredLanguage = null,
      joinedAt = null,
      usernameChangedAt = null,
      displayNameChangedAt = null,
      providers = const <String>[],
      syncEnabled = false,
      emailVerified = true,
      profileComplete = true,
      profileKnown = true,
      deletionPending = false;
  final String id;
  final String displayName;

  /// Handle without the leading «@»; guests have none.
  final String? username;
  final String? email;
  final String? avatarUrl;
  final bool isGuest;

  /// Completed later from the Profile screen; both are optional.
  final int? age;

  /// The date the age is derived from; permanent once written.
  final DateTime? birthDate;
  final String? countryCode;

  /// The preferred interface language as a language tag («ar», «en»).
  final String? preferredLanguage;
  final DateTime? joinedAt;

  /// When the handle last changed; a change is allowed once every 7 days.
  final DateTime? usernameChangedAt;

  /// When the display name last changed; a change is allowed once every 24h.
  final DateTime? displayNameChangedAt;

  /// The sign-in providers linked to this account: «google», «email».
  final List<String> providers;

  /// Stored now; the cloud sync arrives with the real backend.
  final bool syncEnabled;

  /// Whether the account's email address has been verified.
  final bool emailVerified;

  /// Whether the user has finished the profile completion step.
  final bool profileComplete;

  /// False when the profile document could not be read and no cache exists.
  /// The state is unknown, never "incomplete".
  final bool profileKnown;

  /// True when a deletion marker exists for this account and must be resumed.
  final bool deletionPending;

  bool hasProvider(String provider) => providers.contains(provider);

  AppUser copyWith({
    String? id,
    String? displayName,
    String? username,
    String? email,
    String? avatarUrl,
    bool clearAvatar = false,
    bool? isGuest,
    int? age,
    DateTime? birthDate,
    String? countryCode,
    String? preferredLanguage,
    DateTime? joinedAt,
    DateTime? usernameChangedAt,
    DateTime? displayNameChangedAt,
    List<String>? providers,
    bool? syncEnabled,
    bool? emailVerified,
    bool? profileComplete,
    bool? profileKnown,
    bool? deletionPending,
  }) {
    return AppUser(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      email: email ?? this.email,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      isGuest: isGuest ?? this.isGuest,
      age: age ?? this.age,
      birthDate: birthDate ?? this.birthDate,
      countryCode: countryCode ?? this.countryCode,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      joinedAt: joinedAt ?? this.joinedAt,
      usernameChangedAt: usernameChangedAt ?? this.usernameChangedAt,
      displayNameChangedAt: displayNameChangedAt ?? this.displayNameChangedAt,
      providers: providers ?? this.providers,
      syncEnabled: syncEnabled ?? this.syncEnabled,
      emailVerified: emailVerified ?? this.emailVerified,
      profileComplete: profileComplete ?? this.profileComplete,
      profileKnown: profileKnown ?? this.profileKnown,
      deletionPending: deletionPending ?? this.deletionPending,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'displayName': displayName,
    'username': username,
    'email': email,
    'avatarUrl': avatarUrl,
    'isGuest': isGuest,
    'age': age,
    'birthDate': birthDate?.toIso8601String(),
    'countryCode': countryCode,
    'preferredLanguage': preferredLanguage,
    'joinedAt': joinedAt?.toIso8601String(),
    'usernameChangedAt': usernameChangedAt?.toIso8601String(),
    'displayNameChangedAt': displayNameChangedAt?.toIso8601String(),
    'providers': providers,
    'syncEnabled': syncEnabled,
    'emailVerified': emailVerified,
    'profileComplete': profileComplete,
    'profileKnown': profileKnown,
    'deletionPending': deletionPending,
  };

  static AppUser fromJson(Map<String, Object?> json) => AppUser(
    id: json['id'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    username: json['username'] as String?,
    email: json['email'] as String?,
    avatarUrl: json['avatarUrl'] as String?,
    isGuest: json['isGuest'] as bool? ?? false,
    age: (json['age'] as num?)?.toInt(),
    birthDate: DateTime.tryParse(json['birthDate'] as String? ?? ''),
    countryCode: json['countryCode'] as String?,
    preferredLanguage: json['preferredLanguage'] as String?,
    joinedAt: DateTime.tryParse(json['joinedAt'] as String? ?? ''),
    usernameChangedAt: DateTime.tryParse(
      json['usernameChangedAt'] as String? ?? '',
    ),
    displayNameChangedAt: DateTime.tryParse(
      json['displayNameChangedAt'] as String? ?? '',
    ),
    providers: <String>[
      for (final Object? provider
          in (json['providers'] as List<Object?>?) ?? const <Object?>[])
        if (provider is String) provider,
    ],
    syncEnabled: json['syncEnabled'] as bool? ?? true,
    emailVerified: json['emailVerified'] as bool? ?? true,
    profileComplete: json['profileComplete'] as bool? ?? true,
    profileKnown: json['profileKnown'] as bool? ?? true,
    deletionPending: json['deletionPending'] as bool? ?? false,
  );

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.id == id &&
      other.displayName == displayName &&
      other.username == username &&
      other.email == email &&
      other.avatarUrl == avatarUrl &&
      other.isGuest == isGuest &&
      other.age == age &&
      other.birthDate == birthDate &&
      other.countryCode == countryCode &&
      other.preferredLanguage == preferredLanguage &&
      other.joinedAt == joinedAt &&
      other.usernameChangedAt == usernameChangedAt &&
      other.displayNameChangedAt == displayNameChangedAt &&
      other.syncEnabled == syncEnabled &&
      other.emailVerified == emailVerified &&
      other.profileComplete == profileComplete &&
      other.profileKnown == profileKnown &&
      other.deletionPending == deletionPending &&
      listEquals(other.providers, providers);

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    username,
    email,
    avatarUrl,
    isGuest,
    age,
    birthDate,
    countryCode,
    preferredLanguage,
    joinedAt,
    usernameChangedAt,
    displayNameChangedAt,
    syncEnabled,
    emailVerified,
    profileComplete,
    profileKnown,
    deletionPending,
    Object.hashAll(providers),
  );
}
