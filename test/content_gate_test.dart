import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/settings/adult_content.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/auth/domain/app_user.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.user);

  final AppUser? user;

  @override
  Future<AppUser?> build() async => user;
}

AnimeSummary _anime(String title, {List<String> genres = const <String>[]}) =>
    AnimeSummary(
      ref: AnimeRef(sourceId: 'catalogue', key: title, path: '/a/$title'),
      title: title,
      coverUrl: '',
      genres: genres,
    );

AppUser _user({DateTime? birthDate, int? age, bool guest = false}) => guest
    ? const AppUser.guest()
    : AppUser(
        id: 'u',
        displayName: 'A',
        age: age,
        birthDate: birthDate,
        isGuest: false,
        emailVerified: true,
        profileComplete: true,
      );

Future<ProviderContainer> _container({
  AppUser? user,
  bool storedAdult = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    StorageKeys.adultContent: storedAdult,
  });
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final ProviderContainer container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      authControllerProvider.overrideWith(() => _FakeAuthController(user)),
    ],
  );
  addTearDown(container.dispose);
  await container.read(authControllerProvider.future);
  return container;
}

void main() {
  group('normalization', () {
    test('folds the spellings a source may use', () {
      expect(normalizeContentWord('إيتشي'), normalizeContentWord('ايتشي'));
      expect(normalizeContentWord('18+'), '18');
      expect(normalizeContentWord('+18'), '18');
      expect(normalizeContentWord('Hentai'), 'hentai');
      expect(normalizeContentWord('كرتون وكرتون الأطفال'), contains('كرتون'));
    });

    test('recognizes the adult words in both languages', () {
      expect(hasAdultGenre(<String>['إيتشي']), isTrue);
      expect(hasAdultGenre(<String>['Ecchi']), isTrue);
      expect(hasAdultGenre(<String>['+18']), isTrue);
      expect(hasAdultGenre(<String>['للكبار']), isTrue);
      expect(hasAdultGenre(<String>['hentai']), isTrue);
      expect(hasAdultGenre(<String>['أكشن', 'مغامرة']), isFalse);
      expect(hasAdultGenre(<String>['18']), isTrue);
      expect(hasAdultGenre(<String>['كرتون']), isFalse);
    });
  });

  group('the gate', () {
    test('an open gate hides nothing', () {
      const ContentGate gate = ContentGate.open;
      expect(
        gate.hidesSummary(_anime('x', genres: <String>['هنتاي'])),
        isFalse,
      );
      expect(gate.filter(<AnimeSummary>[_anime('a'), _anime('b')]).length, 2);
    });

    test('a closed gate drops the adult works and keeps the rest in order', () {
      const ContentGate gate = ContentGate(hidesAdult: true);
      final List<AnimeSummary> items = <AnimeSummary>[
        _anime('كرتون', genres: <String>['كرتون']),
        _anime('عمل', genres: <String>['هنتاي']),
        _anime('أنمي', genres: <String>['أكشن']),
      ];
      final List<AnimeSummary> kept = gate.filter(items);
      expect(kept.map((AnimeSummary a) => a.title), <String>['كرتون', 'أنمي']);
      expect(gate.allows(genres: <String>['إيتشي'], title: 'x'), isFalse);
    });

    test('a known clean genre is trusted over a suspicious title', () {
      const ContentGate gate = ContentGate(hidesAdult: true);
      expect(
        gate.hides(genres: <String>['أكشن'], title: 'hentai high school'),
        isFalse,
      );
      // With no genre at all the title is the only signal left.
      expect(gate.hides(genres: <String>[], title: 'Hentai High'), isTrue);
      expect(gate.hides(genres: <String>[], title: 'كرتون أطفال'), isFalse);
    });
  });

  group('the +18 lock', () {
    test('everyone starts hidden', () async {
      final ProviderContainer c = await _container(user: null);
      expect(c.read(adultContentPreferenceProvider), isFalse);
      expect(c.read(adultContentEnabledProvider), isFalse);
      expect(c.read(contentGateProvider).hidesAdult, isTrue);
    });

    test('an adult keeps it off until they turn it on', () async {
      final DateTime now = DateTime.now();
      final ProviderContainer c = await _container(
        user: _user(birthDate: DateTime(now.year - 30, 1, 1)),
      );
      expect(c.read(adultUnlockedProvider), isTrue);
      expect(c.read(adultContentEnabledProvider), isFalse);

      await c.read(adultContentPreferenceProvider.notifier).setEnabled(true);
      expect(c.read(adultContentEnabledProvider), isTrue);
      expect(c.read(contentGateProvider).hidesAdult, isFalse);
    });

    test('a synced on is ignored under 18 and for a guest', () async {
      final DateTime now = DateTime.now();
      final ProviderContainer minor = await _container(
        user: _user(birthDate: DateTime(now.year - 15, 1, 1)),
        storedAdult: true,
      );
      expect(minor.read(adultContentPreferenceProvider), isTrue);
      expect(minor.read(adultUnlockedProvider), isFalse);
      expect(minor.read(adultContentEnabledProvider), isFalse);
      expect(minor.read(contentGateProvider).hidesAdult, isTrue);

      final ProviderContainer guest = await _container(
        user: _user(guest: true),
        storedAdult: true,
      );
      expect(guest.read(adultUnlockedProvider), isFalse);
      expect(guest.read(adultContentEnabledProvider), isFalse);
    });

    test('the lock lifts on the birthday, not before', () async {
      final DateTime now = DateTime.now();
      final ProviderContainer tomorrow = await _container(
        user: _user(
          birthDate: DateTime(
            now.year - 18,
            now.month,
            now.day,
          ).add(const Duration(days: 1)),
        ),
        storedAdult: true,
      );
      expect(tomorrow.read(adultUnlockedProvider), isFalse);

      final ProviderContainer today = await _container(
        user: _user(birthDate: DateTime(now.year - 18, now.month, now.day)),
        storedAdult: true,
      );
      expect(today.read(adultUnlockedProvider), isTrue);
      expect(today.read(adultContentEnabledProvider), isTrue);
    });
  });
}
