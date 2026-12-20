import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/models/anime_ref.dart';
import 'package:anilord/core/sources/models/anime_summary.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/anime_list_card.dart';
import 'package:anilord/core/widgets/card_actions_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('an action closes the sheet on its own navigator', (
    WidgetTester tester,
  ) async {
    int runs = 0;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: MaterialApp(
          home: Navigator(
            onGenerateRoute: (RouteSettings settings) =>
                MaterialPageRoute<void>(
                  settings: settings,
                  builder: (BuildContext context) => Scaffold(
                    body: Builder(
                      builder: (BuildContext inner) => Column(
                        children: <Widget>[
                          const Text('page'),
                          TextButton(
                            onPressed: () => showCardActions(
                              inner,
                              title: 'Title',
                              coverUrl: '',
                              actions: <CardAction>[
                                CardAction(
                                  icon: PhosphorIconsRegular.info,
                                  label: 'Details',
                                  onSelected: () => runs++,
                                ),
                                CardAction(
                                  icon: PhosphorIconsRegular.trash,
                                  label: 'Remove',
                                  destructive: true,
                                  onSelected: () => runs += 10,
                                ),
                              ],
                            ),
                            child: const Text('open'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(runs, 10);
    expect(tester.takeException(), isNull);
    // The page underneath was never popped.
    expect(find.text('page'), findsOneWidget);
    expect(find.text('Remove'), findsNothing);
  });

  testWidgets('a card long press reports itself and copies nothing', (
    WidgetTester tester,
  ) async {
    int presses = 0;
    final List<MethodCall> clipboard = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method.startsWith('Clipboard')) clipboard.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    const AnimeSummary anime = AnimeSummary(
      ref: AnimeRef(sourceId: 's', key: 'a'),
      title: 'A title',
      coverUrl: '',
    );

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: AnimeListCard.anime(
              anime: anime,
              onLongPress: () => presses++,
            ),
          ),
        ),
      ),
    );

    await tester.longPress(find.text('A title'));
    await tester.pumpAndSettle();

    expect(presses, 1);
    expect(clipboard, isEmpty);
  });
}
