import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_failure.dart';
import 'package:anilord/features/auth/domain/change_limits.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/presentation/username_rules.dart';

/// The local stand-in for the real authentication backend.
///
/// Accounts and the active session are persisted with shared_preferences, and
/// every call takes a realistic short network delay. The failures are the typed
/// ones the screens handle, so their error states are exercised today. Swapping
/// this class for a Firebase implementation requires no screen change.
class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository(this._preferences);

  final SharedPreferences _preferences;
  final StreamController<AppUser?> _changes =
      StreamController<AppUser?>.broadcast();

  static const Duration _authLatency = Duration(milliseconds: 650);
  static const Duration _registerLatency = Duration(milliseconds: 900);
  static const Duration _googleLatency = Duration(milliseconds: 1100);
  static const Duration _guestLatency = Duration(milliseconds: 300);
  static const Duration _resetLatency = Duration(milliseconds: 700);
  static const Duration _profileLatency = Duration(milliseconds: 450);

  static const int _minimumPasswordLength = 6;
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _usernamePattern = RegExp(r'^[a-z0-9._]{3,20}$');

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _readSession();
    yield* _changes.stream;
  }

  @override
  Future<AppUser> signInWithEmail(String email, String password) async {
    await _wait(_authLatency);
    final normalizedEmail = email.trim().toLowerCase();
    for (final account in _readAccounts()) {
      if (account.email != normalizedEmail) continue;
      if (!account.matches(password)) {
        throw const AuthInvalidCredentialsFailure();
      }
      return _persist(account.toUser());
    }
    throw const AuthInvalidCredentialsFailure();
  }

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  }) async {
    await _wait(_registerLatency);

    final normalizedEmail = email.trim().toLowerCase();
    final normalizedUsername = username.trim().toLowerCase();
    if (!_emailPattern.hasMatch(normalizedEmail)) {
      throw const AuthInvalidCredentialsFailure();
    }
    if (normalizedUsername.isNotEmpty &&
        !_usernamePattern.hasMatch(normalizedUsername)) {
      throw const AuthUsernameTakenFailure();
    }
    if (password.length < _minimumPasswordLength) {
      throw const AuthWeakPasswordFailure();
    }

    final accounts = _readAccounts();
    if (accounts.any((account) => account.email == normalizedEmail)) {
      throw const AuthEmailInUseFailure();
    }
    if (normalizedUsername.isNotEmpty &&
        accounts.any((account) => account.username == normalizedUsername)) {
      throw const AuthUsernameTakenFailure();
    }

    final account = _LocalAccount(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      displayName: displayName.trim().length <= 30
          ? displayName.trim()
          : displayName.trim().substring(0, 30),
      username: '',
      email: normalizedEmail,
      avatarUrl: null,
      secret: _seal(password),
      joinedAt: DateTime.now(),
      providers: const <String>['email'],
      profileComplete: false,
    );
    accounts.add(account);
    await _writeAccounts(accounts);
    return _persist(account.toUser());
  }

  @override
  Future<AppUser> signInWithGoogle() async {
    await _wait(_googleLatency);
    final accounts = _readAccounts();
    const String email = 'ahmed.google@anilord.app';
    int index = accounts.indexWhere((_LocalAccount a) => a.email == email);
    if (index == -1) {
      final _LocalAccount account = _LocalAccount(
        id: 'google-sample-account',
        displayName: 'أحمد العتيبي',
        username: '',
        email: email,
        secret: '',
        joinedAt: DateTime.now(),
        providers: const <String>['google'],
        profileComplete: false,
      );
      accounts.add(account);
      await _writeAccounts(accounts);
      return _persist(account.toUser());
    }
    return _persist(accounts[index].toUser());
  }

  @override
  Future<AppUser> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  }) async {
    await _wait(_profileLatency);
    final String normalized = normalizeUsername(username);
    final String name = displayName.trim();
    if (!isValidUsername(normalized) || name.length < 2 || name.length > 30) {
      throw const AuthUsernameTakenFailure();
    }
    final int age = ageFromBirthDate(birthDate);
    if (!isOldEnough(age)) throw const AuthAgeRestrictedFailure();
    final AppUser? session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final int index = accounts.indexWhere((_LocalAccount a) => a.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final _LocalAccount current = accounts[index];
    if (current.profileComplete) return _persist(current.toUser());
    if (accounts.any(
      (_LocalAccount a) => a.id != current.id && a.username == normalized,
    )) {
      throw const AuthUsernameTakenFailure();
    }
    final _LocalAccount updated = current.copyWith(
      displayName: name,
      username: normalized,
      avatarUrl: avatarUrl,
      age: age,
      countryCode: countryCode,
      profileComplete: true,
    );
    accounts[index] = updated;
    await _writeAccounts(accounts);
    return _persist(updated.toUser());
  }

  @override
  Future<AppUser> continueAsGuest() async {
    await _wait(_guestLatency);
    return _persist(const AppUser.guest());
  }

  @override
  Future<AppUser> completeGoogleLink({
    required String email,
    required String password,
  }) async {
    await signInWithEmail(email, password);
    return linkProvider('google');
  }

  @override
  void setLanguageCode(String languageCode) {}

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<EmailVerificationCheck> checkEmailVerified() async =>
      EmailVerificationCheck.verified;

  @override
  Future<void> verifyBeforeUpdateEmail(String newEmail) async {}

  @override
  Future<bool> checkUsernameAvailable(String username) async {
    final String normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final AppUser? session = _readSession();
    return !_readAccounts().any(
      (account) =>
          account.username == normalized &&
          (session == null || account.id != session.id),
    );
  }

  @override
  Future<DateTime> fetchServerTime() async => DateTime.now().toUtc();

  @override
  Future<void> sendPasswordReset(String email) async {
    await _wait(_resetLatency);
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) => _updateIdentity(
    displayName: displayName.trim(),
    username: username.trim().toLowerCase(),
    avatarUrl: avatarUrl,
    clearAvatar: clearAvatar,
  );

  @override
  Future<AppUser> updateDisplayName(String displayName) =>
      _updateIdentity(displayName: displayName.trim());

  @override
  Future<AppUser> updateUsername(String username) =>
      _updateIdentity(username: username.trim().toLowerCase());

  Future<AppUser> _updateIdentity({
    String? displayName,
    String? username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    await _wait(_profileLatency);
    final AppUser? session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();

    final accounts = _readAccounts();
    final int index = accounts.indexWhere((account) => account.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final _LocalAccount current = accounts[index];
    final String nextDisplayName = displayName ?? current.displayName;
    final String nextUsername = username ?? current.username;
    if (username != null && !isValidUsername(nextUsername)) {
      throw const AuthUsernameTakenFailure();
    }
    if (accounts.any(
      (account) =>
          account.id != session.id && account.username == nextUsername,
    )) {
      throw const AuthUsernameTakenFailure();
    }

    final DateTime now = DateTime.now().toUtc();
    final bool onboarding = !current.profileComplete;
    final bool displayChanging =
        nextDisplayName.isNotEmpty && nextDisplayName != current.displayName;
    final bool usernameChanging =
        nextUsername.isNotEmpty && nextUsername != current.username;
    DateTime? displayNameChangedAt = current.displayNameChangedAt;
    DateTime? usernameChangedAt = current.usernameChangedAt;

    if (usernameChanging && current.username.isNotEmpty && !onboarding) {
      final DateTime? next = changeAllowedAt(
        current.usernameChangedAt,
        cooldown: kUsernameCooldownLimit,
        now: now,
      );
      if (next != null) throw AuthUsernameCooldownFailure(nextAllowed: next);
      usernameChangedAt = now;
    }
    if (displayChanging && current.displayName.isNotEmpty && !onboarding) {
      final DateTime? next = changeAllowedAt(
        current.displayNameChangedAt,
        cooldown: kDisplayNameCooldownLimit,
        now: now,
      );
      if (next != null) {
        throw AuthDisplayNameCooldownFailure(nextAllowed: next);
      }
      displayNameChangedAt = now;
    }

    final account = current.copyWith(
      displayName: nextDisplayName,
      username: nextUsername,
      avatarUrl: avatarUrl,
      clearAvatar: clearAvatar,
      usernameChangedAt: usernameChangedAt,
      displayNameChangedAt: displayNameChangedAt,
      profileComplete: true,
    );
    accounts[index] = account;
    await _writeAccounts(accounts);
    return _persist(account.toUser());
  }

  @override
  Future<AppUser> updateDetails({
    int? age,
    DateTime? birthDate,
    String? countryCode,
    String? preferredLanguage,
    bool? syncEnabled,
    bool? profileComplete,
  }) async {
    await _wait(_profileLatency);
    final int? resolvedAge = birthDate == null ? age : ageFromBirthDate(birthDate);
    if (resolvedAge != null && !isOldEnough(resolvedAge)) {
      throw const AuthAgeRestrictedFailure();
    }
    final AppUser? session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final index = accounts.indexWhere((account) => account.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final account = accounts[index].copyWith(
      age: resolvedAge,
      countryCode: countryCode,
      preferredLanguage: preferredLanguage,
      syncEnabled: syncEnabled,
      profileComplete: profileComplete,
    );
    accounts[index] = account;
    await _writeAccounts(accounts);
    return _persist(account.toUser());
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _wait(_profileLatency);
    if (newPassword.length < _minimumPasswordLength) {
      throw const AuthWeakPasswordFailure();
    }
    final session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final index = accounts.indexWhere((account) => account.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final account = accounts[index];
    if (!account.matches(currentPassword)) {
      throw const AuthInvalidCredentialsFailure();
    }
    accounts[index] = account.copyWith(secret: _seal(newPassword));
    await _writeAccounts(accounts);
  }

  @override
  Future<AppUser> linkProvider(String provider) async {
    await _wait(_profileLatency);
    final session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final index = accounts.indexWhere((account) => account.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final account = accounts[index];
    if (account.providers.contains(provider)) return _persist(account.toUser());
    final updated = account.copyWith(
      providers: <String>[...account.providers, provider],
    );
    accounts[index] = updated;
    await _writeAccounts(accounts);
    return _persist(updated.toUser());
  }

  @override
  Future<AppUser> linkEmailPassword({required String password}) async {
    await _wait(_profileLatency);
    if (password.length < _minimumPasswordLength) {
      throw const AuthWeakPasswordFailure();
    }
    final AppUser? session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final index = accounts.indexWhere((account) => account.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final account = accounts[index];
    final List<String> providers = <String>[
      ...account.providers.where((String provider) => provider != 'email'),
      'email',
    ];
    final updated = account.copyWith(
      secret: _seal(password),
      providers: providers,
    );
    accounts[index] = updated;
    await _writeAccounts(accounts);
    return _persist(updated.toUser());
  }

  @override
  Future<AppUser> unlinkProvider(String provider) async {
    await _wait(_profileLatency);
    final AppUser? session = _readSession();
    if (session == null) throw const AuthInvalidCredentialsFailure();
    final accounts = _readAccounts();
    final int index = accounts.indexWhere((_LocalAccount a) => a.id == session.id);
    if (index == -1) throw const AuthInvalidCredentialsFailure();
    final _LocalAccount account = accounts[index];
    final List<String> next = <String>[
      for (final String item in account.providers)
        if (item != provider) item,
    ];
    if (next.isEmpty) throw const AuthOperationNotAllowedFailure();
    final updated = account.copyWith(providers: next);
    accounts[index] = updated;
    await _writeAccounts(accounts);
    return _persist(updated.toUser());
  }

  @override
  Future<void> reauthenticate({String? password, bool google = false}) async {
    await _wait(const Duration(milliseconds: 150));
  }

  @override
  Future<void> deleteAccount() async {
    await _wait(_profileLatency);
    final session = _readSession();
    if (session != null) {
      final accounts = _readAccounts()
        ..removeWhere((account) => account.id == session.id);
      await _writeAccounts(accounts);
    }
    await _preferences.remove(StorageKeys.authSession);
    _publish(null);
  }

  @override
  Future<void> signOut() async {
    await _wait(const Duration(milliseconds: 150));
    // Without this the stored session would sign the same account back in on
    // the next launch, after its data has been wiped.
    await _preferences.remove(StorageKeys.authSession);
    _publish(null);
  }

  @override
  Future<void> clearLocalCaches() async {}

  /// Closes the change channel when the provider is disposed.
  void dispose() {
    _changes.close();
  }

  AppUser? _readSession() {
    final stored = _preferences.getString(StorageKeys.authSession);
    if (stored == null) return null;
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map) return null;
      return AppUser.fromJson(decoded.cast<String, Object?>());
    } on FormatException {
      return null;
    }
  }

  AppUser _persist(AppUser user) {
    // The write is intentionally not awaited by the callers: the in-memory
    // session already reflects the user, and preferences write fast.
    unawaited(
      _preferences.setString(StorageKeys.authSession, jsonEncode(user.toJson())),
    );
    _publish(user);
    return user;
  }

  void _publish(AppUser? user) {
    if (!_changes.isClosed) _changes.add(user);
  }

  List<_LocalAccount> _readAccounts() {
    final stored = _preferences.getString(StorageKeys.authAccounts);
    if (stored == null) return <_LocalAccount>[];
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! List) return <_LocalAccount>[];
      return <_LocalAccount>[
        for (final entry in decoded)
          if (entry is Map) _LocalAccount.fromJson(entry.cast<String, Object?>()),
      ];
    } on FormatException {
      return <_LocalAccount>[];
    }
  }

  Future<void> _writeAccounts(List<_LocalAccount> accounts) async {
    await _preferences.setString(
      StorageKeys.authAccounts,
      jsonEncode([for (final account in accounts) account.toJson()]),
    );
  }

  /// Produces a salted hash for the mock account list. This is not real
  /// credential storage; Firebase replaces it in the next stage.
  static String _seal(String password) {
    final random = Random.secure();
    final salt = List<int>.generate(
      8,
      (_) => random.nextInt(256),
      growable: false,
    );
    return '${_hex(salt)}:${_hash(password, salt)}';
  }

  static bool _matches(String password, String secret) {
    final parts = secret.split(':');
    if (parts.length != 2) return false;
    final salt = _unhex(parts.first);
    if (salt.isEmpty) return false;
    return _hash(password, salt) == parts.last;
  }

  static String _hash(String password, List<int> salt) {
    // FNV-1a over the salted password, kept in 32-bit arithmetic.
    var hash = 0x811c9dc5;
    for (final unit in utf8.encode(password)) {
      hash = (hash ^ unit) & 0xffffffff;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    for (final unit in salt) {
      hash = (hash ^ unit) & 0xffffffff;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static String _hex(List<int> bytes) => [
    for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
  ].join();

  static List<int> _unhex(String value) {
    if (value.length.isOdd) return const <int>[];
    final bytes = <int>[];
    for (var i = 0; i < value.length; i += 2) {
      final byte = int.tryParse(value.substring(i, i + 2), radix: 16);
      if (byte == null) return const <int>[];
      bytes.add(byte);
    }
    return bytes;
  }

  static Future<void> _wait(Duration latency) =>
      Future<void>.delayed(latency);
}

/// One account in the local mock store.
class _LocalAccount {
  const _LocalAccount({
    required this.id,
    required this.displayName,
    required this.username,
    required this.email,
    required this.secret,
    this.avatarUrl,
    this.age,
    this.countryCode,
    this.preferredLanguage,
    this.joinedAt,
    this.usernameChangedAt,
    this.displayNameChangedAt,
    this.providers = const <String>[],
    this.syncEnabled = true,
    this.profileComplete = true,
  });

  final String id;
  final String displayName;
  final String username;
  final String email;
  final String secret;
  final String? avatarUrl;
  final int? age;
  final String? countryCode;
  final String? preferredLanguage;
  final DateTime? joinedAt;
  final DateTime? usernameChangedAt;
  final DateTime? displayNameChangedAt;
  final List<String> providers;
  final bool syncEnabled;
  final bool profileComplete;

  bool matches(String password) =>
      LocalAuthRepository._matches(password, secret);

  _LocalAccount copyWith({
    String? displayName,
    String? username,
    String? avatarUrl,
    bool clearAvatar = false,
    String? secret,
    int? age,
    String? countryCode,
    String? preferredLanguage,
    DateTime? usernameChangedAt,
    DateTime? displayNameChangedAt,
    bool? syncEnabled,
    List<String>? providers,
    bool? profileComplete,
  }) => _LocalAccount(
    id: id,
    displayName: displayName ?? this.displayName,
    username: username ?? this.username,
    email: email,
    secret: secret ?? this.secret,
    avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
    age: age ?? this.age,
    countryCode: countryCode ?? this.countryCode,
    preferredLanguage: preferredLanguage ?? this.preferredLanguage,
    joinedAt: joinedAt,
    usernameChangedAt: usernameChangedAt ?? this.usernameChangedAt,
    displayNameChangedAt: displayNameChangedAt ?? this.displayNameChangedAt,
    providers: providers ?? this.providers,
    syncEnabled: syncEnabled ?? this.syncEnabled,
    profileComplete: profileComplete ?? this.profileComplete,
  );

  AppUser toUser() => AppUser(
    id: id,
    displayName: displayName,
    username: username,
    email: email,
    avatarUrl: avatarUrl,
    age: age,
    countryCode: countryCode,
    preferredLanguage: preferredLanguage,
    joinedAt: joinedAt,
    usernameChangedAt: usernameChangedAt,
    displayNameChangedAt: displayNameChangedAt,
    providers: providers,
    syncEnabled: syncEnabled,
    profileComplete: profileComplete,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'displayName': displayName,
    'username': username,
    'email': email,
    'secret': secret,
    'avatarUrl': avatarUrl,
    'age': age,
    'countryCode': countryCode,
    'preferredLanguage': preferredLanguage,
    'joinedAt': joinedAt?.toIso8601String(),
    'usernameChangedAt': usernameChangedAt?.toIso8601String(),
    'displayNameChangedAt': displayNameChangedAt?.toIso8601String(),
    'providers': providers,
    'syncEnabled': syncEnabled,
    'profileComplete': profileComplete,
  };

  static _LocalAccount fromJson(Map<String, Object?> json) => _LocalAccount(
    id: json['id'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    username: json['username'] as String? ?? '',
    email: json['email'] as String? ?? '',
    secret: json['secret'] as String? ?? '',
    avatarUrl: json['avatarUrl'] as String?,
    age: (json['age'] as num?)?.toInt(),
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
      for (final Object? provider in
          (json['providers'] as List<Object?>?) ?? const <Object?>[])
        if (provider is String) provider,
    ],
    syncEnabled: json['syncEnabled'] as bool? ?? true,
    profileComplete: json['profileComplete'] as bool? ?? true,
  );
}
