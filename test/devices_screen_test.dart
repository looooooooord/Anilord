import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/devices/domain/device_record.dart';
import 'package:anilord/features/devices/presentation/devices_screen.dart';

DeviceRecord _device(
  String id, {
  String name = 'Pixel 9',
  bool revoked = false,
  DateTime? lastActiveAt,
}) =>
    DeviceRecord(
      id: id,
      name: name,
      platform: 'android',
      appVersion: '1.4.1',
      createdAt: DateTime(2026, 1, 1),
      lastActiveAt: lastActiveAt ?? DateTime(2026, 12, 7, 9),
      revoked: revoked,
    );

Widget _harness({
  required AsyncValue<List<DeviceRecord>> devices,
  required Future<void> Function(DeviceRecord) onSignOutDevice,
  required Future<void> Function() onSignOutOthers,
  Future<void> Function()? onSignOutThis,
}) {
  return ProviderScope(
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Scaffold(
        body: DevicesView(
          devices: devices,
          myDeviceId: 'mine',
          now: DateTime(2026, 12, 7, 10),
          onRetry: () {},
          onSignOutThisDevice: onSignOutThis ?? () async {},
          onSignOutDevice: onSignOutDevice,
          onSignOutOthers: onSignOutOthers,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('lists the devices, marks this one, and signs another out', (
    WidgetTester tester,
  ) async {
    DeviceRecord? revoked;
    await tester.pumpWidget(
      _harness(
        devices: AsyncValue<List<DeviceRecord>>.data(<DeviceRecord>[
          _device('mine', name: 'My phone'),
          _device('other', name: 'Tablet'),
        ]),
        onSignOutDevice: (DeviceRecord device) async => revoked = device,
        onSignOutOthers: () async {},
      ),
    );

    expect(find.text('My phone'), findsOneWidget);
    expect(find.text('Tablet'), findsOneWidget);
    expect(find.text('هذا الجهاز'), findsOneWidget);

    // The other device's row action, then the confirm dialog's action.
    await tester.tap(find.widgetWithText(TextButton, 'تسجيل الخروج').last);
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الخروج من هذا الجهاز؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(revoked?.id, 'other');
  });

  testWidgets('sign out of all other devices asks first and runs', (
    WidgetTester tester,
  ) async {
    int others = 0;
    await tester.pumpWidget(
      _harness(
        devices: AsyncValue<List<DeviceRecord>>.data(<DeviceRecord>[
          _device('mine', name: 'My phone'),
          _device('other', name: 'Tablet'),
        ]),
        onSignOutDevice: (DeviceRecord device) async {},
        onSignOutOthers: () async => others++,
      ),
    );

    await tester.tap(find.text('تسجيل الخروج من كل الأجهزة الأخرى'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الخروج من بقية الأجهزة؟'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(others, 1);
  });

  testWidgets('a revoked device is shown as signed out with no action', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        devices: AsyncValue<List<DeviceRecord>>.data(<DeviceRecord>[
          _device('mine', name: 'My phone'),
          _device('gone', name: 'Old phone', revoked: true),
        ]),
        onSignOutDevice: (DeviceRecord device) async {},
        onSignOutOthers: () async {},
      ),
    );

    expect(find.text('تم تسجيل الخروج'), findsOneWidget);
    // One action only: this device. The revoked row has none.
    expect(find.widgetWithText(TextButton, 'تسجيل الخروج'), findsOneWidget);
  });

  testWidgets('the error state offers a retry and the empty state its line', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        devices: AsyncValue<List<DeviceRecord>>.error(
          StateError('offline'),
          StackTrace.empty,
        ),
        onSignOutDevice: (DeviceRecord device) async {},
        onSignOutOthers: () async {},
      ),
    );
    expect(find.text('تعذّر تحميل الأجهزة'), findsOneWidget);

    await tester.pumpWidget(
      _harness(
        devices: AsyncValue<List<DeviceRecord>>.data(
          const <DeviceRecord>[],
        ),
        onSignOutDevice: (DeviceRecord device) async {},
        onSignOutOthers: () async {},
      ),
    );
    expect(find.text('لا توجد أجهزة أخرى على هذا الحساب'), findsOneWidget);
  });
}
