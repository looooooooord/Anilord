import 'package:anilord/core/sources/sources/catalogue_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a document reference with a leading slash is cleaned', () {
    // Firestore answers 400 for a path that starts with a slash, which is why
    // every episode of these titles was missing.
    expect(
      canonicalAnimePath(
        docRef: '/anime_list/Ore dake Level Up na Ken',
        path: null,
        key: 'Ore dake Level Up na Ken',
      ),
      'anime_list/Ore dake Level Up na Ken',
    );
  });

  test('the clean path field wins over the document reference', () {
    expect(
      canonicalAnimePath(
        docRef: '/anime_list/Jujutsu Kaisen 2nd Season',
        path: 'anime_list/Jujutsu Kaisen 2nd Season',
        key: 'Jujutsu Kaisen 2nd Season',
      ),
      'anime_list/Jujutsu Kaisen 2nd Season',
    );
  });

  test('a missing path falls back to the collection and the key', () {
    expect(
      canonicalAnimePath(docRef: '   ', path: null, key: 'One Piece'),
      'anime_list/One Piece',
    );
    expect(
      canonicalAnimePath(docRef: null, path: null, key: 'X'),
      'anime_list/X',
    );
    expect(
      canonicalAnimePath(docRef: 'One Piece', key: 'One Piece'),
      'anime_list/One Piece',
    );
  });

  test('a nested path is kept as published', () {
    expect(
      canonicalAnimePath(docRef: '/anime_list/A/episodes', key: 'A'),
      'anime_list/A/episodes',
    );
  });
}
