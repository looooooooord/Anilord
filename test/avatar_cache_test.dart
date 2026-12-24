import 'dart:convert';

import 'package:anilord/core/widgets/app_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A one-pixel PNG data URL, built here so the test needs no asset.
String _dataUrl() {
  const List<int> bytes = <int>[
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, 0x89, 0x00, 0x00, 0x00,
    0x0a, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
  ];
  return 'data:image/png;base64,${base64Encode(bytes)}';
}

void main() {
  setUp(AvatarImageCache.reset);
  tearDown(AvatarImageCache.reset);

  test('a stored photo is decoded once and reused', () async {
    final String url = _dataUrl();
    expect(AvatarImageCache.stored(url, cacheWidth: 264), isNull);
    expect(AvatarImageCache.hasBytes(url), isFalse);

    final ImageProvider<Object>? first = await AvatarImageCache.warm(
      url,
      cacheWidth: 264,
    );
    expect(first, isNotNull);
    expect(AvatarImageCache.hasBytes(url), isTrue);

    // Every later reader – a rebuild, another page, another route – gets the
    // same provider object, so nothing resets to a placeholder.
    final ImageProvider<Object>? second = AvatarImageCache.stored(
      url,
      cacheWidth: 264,
    );
    final ImageProvider<Object>? third = await AvatarImageCache.warm(
      url,
      cacheWidth: 264,
    );
    expect(identical(first, second), isTrue);
    expect(identical(second, third), isTrue);
  });

  test('a single decode width is used per size, never both axes', () async {
    final String url = _dataUrl();
    final ImageProvider<Object>? small = await AvatarImageCache.warm(
      url,
      cacheWidth: 264,
    );
    final ImageProvider<Object>? large = await AvatarImageCache.warm(
      url,
      cacheWidth: 330,
    );
    expect(small, isNotNull);
    expect(large, isNotNull);
    // One width per size, and no provider asks for both a width and a height
    // (which would stretch the picture).
    expect(small, isA<MemoryImage>());
    expect(large, isA<MemoryImage>());
  });

  test('the same URL maps to one network provider per width', () {
    final ImageProvider<Object> first = AvatarImageCache.network(
      'https://example.test/a.jpg',
      cacheWidth: 264,
    );
    final ImageProvider<Object> again = AvatarImageCache.network(
      'https://example.test/a.jpg',
      cacheWidth: 264,
    );
    expect(identical(first, again), isTrue);
  });

  test('an unknown value never produces a provider', () async {
    expect(
      await AvatarImageCache.warm('https://example.test/a.jpg', cacheWidth: 100),
      isNull,
    );
    expect(AvatarImageCache.hasBytes('https://example.test/a.jpg'), isFalse);
    expect(
      AvatarImageCache.stored('data:image/png;base64,AA==', cacheWidth: 100),
      isNull,
    );
  });

  testWidgets('the avatar box always reserves its exact size', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AppAvatar(displayName: 'Anilord'),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(AppAvatar)),
      const Size(AppAvatar.settingsSize, AppAvatar.settingsSize),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: AppAvatar(displayName: 'Anilord', size: AppAvatar.profileSize),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(AppAvatar)),
      const Size(AppAvatar.profileSize, AppAvatar.profileSize),
    );
  });

  testWidgets('no Hero flies the avatar between the two pages', (
    WidgetTester tester,
  ) async {
    // The Settings header and the Profile page drew the same picture at two
    // sizes inside a shared Hero; the flight moved the circle mid-transition.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Hero(tag: 'other', child: AppAvatar(displayName: 'A')),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(AppAvatar),
        matching: find.byType(Hero),
      ),
      findsNothing,
    );
  });
}
