import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/removed_source_migration.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/widgets/unavailable_badge.dart';
import 'package:anilord/features/details/presentation/anime_details_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => ProviderScope(
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    home: child,
  ),
);

void main() {
  testWidgets('saved work from the removed catalogue gets the badge', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const Scaffold(body: Center(child: UnavailableBadge()))),
    );
    expect(find.text('غير متاح'), findsOneWidget);
  });

  testWidgets('unavailable details offers removal and makes no request', (
    WidgetTester tester,
  ) async {
    const AnimeRef ref = AnimeRef(sourceId: kRemovedSourceId, key: 'saved');
    await tester.pumpWidget(_wrap(AnimeDetailsScreen(opaque: ref.opaque)));
    await tester.pumpAndSettle();
    expect(find.text('هذا العمل لم يعد متاحاً'), findsOneWidget);
    expect(find.text('إزالة من المكتبة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
