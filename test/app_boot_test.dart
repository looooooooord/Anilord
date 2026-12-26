import 'dart:async';

import 'package:anilord/app.dart';
import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/startup/startup_providers.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/domain/auth_repository.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/entry/presentation/entry_shell.dart';
import 'package:anilord/features/setup/presentation/setup_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A repository that needs no Firebase, used to boot the real app root.
class _StubAuthRepository implements AuthRepository {
  String? languageCode;

  @override
  Stream<AppUser?> authStateChanges() => Stream<AppUser?>.value(null);

  @override
  void setLanguageCode(String languageCode) {
    this.languageCode = languageCode;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('setting the language before the backend never touches the repository', () {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith(
          (Ref ref) => throw StateError('preferences required'),
        ),
        // Firebase is not initialized yet: constructing the repository or
        // reading Firebase here would fail the first frame.
        authRepositoryProvider.overrideWith(
          (Ref ref) => throw StateError('backend not ready'),
        ),
      ],
    );
    addTearDown(container.dispose);
    expect(
      () => container
          .read(authControllerProvider.notifier)
          .setLanguageCode('en'),
      returnsNormally,
    );
  });

  testWidgets(
    'the real app root mounts before Firebase and leaves the entry stage',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        StorageKeys.setupDone: false,
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final _StubAuthRepository repository = _StubAuthRepository();
      final ProviderContainer container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          backendBootstrapperProvider.overrideWithValue(
            BackendBootstrap(() async {}),
          ),
          authRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      // The app is built before Firebase initializes; building the auth
      // repository or applying the language must not touch Firebase here.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AnilordApp(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(EntryShell), findsOneWidget);

      // The entry stage leaves for the first-run setup on its own timers.
      await tester.pump(const Duration(milliseconds: 3200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(routerProvider).state.uri.path, AppRoutes.setup);
      expect(find.byType(SetupScreen), findsOneWidget);
      expect(repository.languageCode, isNotNull);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
