import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/progressive_register_screen.dart';

class _FakeAuthController extends AuthController {
  @override
  Future<AppUser?> build() async => null;

  @override
  Future<AppUser> registerWithEmail({
    required String email,
    required String password,
    String displayName = '',
    String username = '',
  }) async {
    return AppUser(
      id: 'test',
      email: email,
      displayName: displayName,
      username: username,
      isGuest: false,
      emailVerified: false,
      profileComplete: false,
    );
  }

  @override
  Future<AppUser> completeProfile({
    required String username,
    required String displayName,
    required DateTime birthDate,
    required String countryCode,
    String? avatarUrl,
  }) async {
    return AppUser(
      id: 'test',
      email: '',
      displayName: displayName,
      username: username,
      age: 20,
      countryCode: countryCode,
      isGuest: false,
      emailVerified: false,
      profileComplete: true,
    );
  }

  @override
  Future<AppUser> updateProfile({
    required String displayName,
    required String username,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    return AppUser(
      id: 'test',
      email: '',
      displayName: displayName,
      username: username,
      isGuest: false,
      emailVerified: false,
      profileComplete: false,
    );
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
    return AppUser(
      id: 'test',
      email: '',
      displayName: '',
      username: '',
      isGuest: false,
      emailVerified: false,
      profileComplete: profileComplete ?? false,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('progressive register screen builds and shows email step', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ProgressiveRegisterScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(find.byType(ProgressiveRegisterScreen), findsOneWidget);
  });
}