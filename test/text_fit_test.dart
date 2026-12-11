import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/settings/app_settings.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_buttons.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:anilord/features/settings/presentation/widgets/settings_group.dart';

// Every width the app is laid out for, from the smallest phone to a wide
// tablet, in both orientations.
const List<double> _widths = <double>[320, 360, 412, 600, 840, 1280];

Size _portrait(double width) => Size(width, width * 1.8 > 480 ? width * 1.8 : 480);
Size _landscape(double width) =>
    Size(width, width * 0.55 > 320 ? width * 0.55 : 320);

/// One page with the shared pieces the reported screens use: an info row with
/// a value, a row with a trailing switch, a primary/tonal action pair, and a
/// single action button.
Widget _page({
  required Size size,
  required double scale,
  required bool rtl,
}) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: Locale(rtl ? 'ar' : 'en'),
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(scale),
      ),
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          // A non-lazy column, so every label is built for the check even on
          // a short landscape window.
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
              SettingsSection(
                title: rtl ? 'معلومات الحساب' : 'Account information',
                children: <Widget>[
                  SettingsRow(
                    icon: PhosphorIconsRegular.envelopeSimple,
                    title: rtl ? 'البريد الإلكتروني' : 'Email address',
                    value: 'someone@example.com',
                    onTap: () {},
                  ),
                  SettingsRow(
                    icon: PhosphorIconsRegular.bell,
                    title: rtl ? 'الإشعارات' : 'Notifications',
                    subtitle: rtl
                        ? 'تنبيه عند نزول حلقة جديدة'
                        : 'Alert me about a new episode',
                    showChevron: false,
                    trailing: Switch(value: true, onChanged: (_) {}),
                  ),
                ],
              ),
              AppActionRow(
                actions: <AppAction>[
                  AppAction(
                    label: rtl ? 'شاهد الآن' : 'Watch now',
                    icon: PhosphorIconsFill.play,
                    onPressed: () {},
                  ),
                  AppAction(
                    label: rtl ? 'التفاصيل' : 'Details',
                    icon: PhosphorIconsRegular.info,
                    variant: AppButtonVariant.tonal,
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                label: rtl ? 'حفظ التغييرات' : 'Save changes',
                onPressed: () {},
              ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A short label must be laid out whole: no ellipsis, no clipped lines.
void _expectWholeLabel(WidgetTester tester, String label) {
  final Finder finder = find.text(label);
  expect(finder, findsWidgets, reason: '«$label» is missing');
  for (final Text text in tester.widgetList<Text>(finder)) {
    expect(
      text.overflow,
      isNot(TextOverflow.ellipsis),
      reason: '«$label» may not end in an ellipsis',
    );
  }
  for (final RenderParagraph paragraph in tester.renderObjectList<RenderParagraph>(
    finder,
  )) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '«$label» is cut off',
    );
  }
}

void main() {
  group('the shared page pieces never cut a short label', () {
    for (final double width in _widths) {
      for (final (String orientation, Size size) in <(String, Size)>[
        ('portrait', _portrait(width)),
        ('landscape', _landscape(width)),
      ]) {
        for (final double scale in <double>[1.0, 1.3]) {
          for (final bool rtl in <bool>[true, false]) {
            testWidgets(
              '$width $orientation ${scale}x ${rtl ? 'Arabic' : 'English'}',
              (WidgetTester tester) async {
                tester.view.physicalSize = size * 3;
                tester.view.devicePixelRatio = 3;
                addTearDown(tester.view.reset);

                await tester.pumpWidget(
                  _page(size: size, scale: scale, rtl: rtl),
                );
                await tester.pump();

                expect(tester.takeException(), isNull);
                for (final String label in rtl
                    ? <String>[
                        'البريد الإلكتروني',
                        'الإشعارات',
                        'شاهد الآن',
                        'التفاصيل',
                        'حفظ التغييرات',
                      ]
                    : <String>[
                        'Email address',
                        'Notifications',
                        'Watch now',
                        'Details',
                        'Save changes',
                      ]) {
                  _expectWholeLabel(tester, label);
                }
              },
            );
          }
        }
      }
    }
  });

  group('a popup keeps its action labels whole', () {
    for (final double width in <double>[320, 412, 600, 840]) {
      for (final double scale in <double>[1.0, 1.3]) {
        for (final bool rtl in <bool>[true, false]) {
          testWidgets(
            'popup at $width, ${scale}x, ${rtl ? 'Arabic' : 'English'}',
            (WidgetTester tester) async {
              final Size size = _portrait(width);
              tester.view.physicalSize = size * 3;
              tester.view.devicePixelRatio = 3;
              addTearDown(tester.view.reset);

              await tester.pumpWidget(
                MaterialApp(
                  theme: AppTheme.light,
                  locale: Locale(rtl ? 'ar' : 'en'),
                  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
                    AppLocalizations.delegate,
                    ...GlobalMaterialLocalizations.delegates,
                  ],
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: size,
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Directionality(
                      textDirection:
                          rtl ? TextDirection.rtl : TextDirection.ltr,
                      child: Scaffold(
                        body: Builder(
                          builder: (BuildContext context) => Center(
                            child: TextButton(
                              onPressed: () => AppSheets.centered<void>(
                                context,
                                builder: (BuildContext sheetContext) =>
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        Text(rtl ? 'عنوان' : 'Title'),
                                        const SizedBox(height: AppSpacing.md),
                                        AppActionRow(
                                          actions: <AppAction>[
                                            AppAction(
                                              label:
                                                  rtl ? 'شاهد الآن' : 'Watch now',
                                              icon: PhosphorIconsFill.play,
                                              onPressed: () {},
                                            ),
                                            AppAction(
                                              label:
                                                  rtl ? 'التفاصيل' : 'Details',
                                              icon: PhosphorIconsRegular.info,
                                              variant: AppButtonVariant.tonal,
                                              onPressed: () {},
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                              ),
                              child: const Text('open'),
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

              expect(tester.takeException(), isNull);
              _expectWholeLabel(tester, rtl ? 'شاهد الآن' : 'Watch now');
              _expectWholeLabel(tester, rtl ? 'التفاصيل' : 'Details');
            },
          );
        }
      }
    }
  });

  test('the device font size is kept and capped at 1.3', () {
    expect(resolveTextScale(1.0, AppTextScale.normal), 1.0);
    expect(resolveTextScale(1.3, AppTextScale.normal), 1.3);
    expect(resolveTextScale(1.0, AppTextScale.large), 1.15);
    expect(resolveTextScale(1.3, AppTextScale.large), 1.3);
    expect(resolveTextScale(0.8, AppTextScale.small), 0.9);
  });
}
