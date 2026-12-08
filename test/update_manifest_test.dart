import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:anilord/core/updates/update_manifest.dart';

const String _sha =
    'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';

Map<String, Object?> _manifest({
  String version = '0.2.0',
  int versionCode = 2,
  Map<String, Object?>? apks,
}) => <String, Object?>{
  'version': version,
  'versionCode': versionCode,
  'notes': <String, Object?>{
    'ar': <String, Object?>{
      'additions': <String>['نافذة تحديث جديدة'],
      'fixes': <String>['إصلاح التنزيل'],
    },
    'en': <String, Object?>{
      'additions': <String>['A new update card'],
      'fixes': <String>[],
    },
  },
  'apks':
      apks ??
      <String, Object?>{
        'arm64-v8a': <String, Object?>{
          'name': 'Anilord-0.2.0-arm64-v8a.apk',
          'url': 'https://example.com/Anilord-0.2.0-arm64-v8a.apk',
          'size': 23000000,
          'sha256': _sha,
        },
        'universal': <String, Object?>{
          'name': 'Anilord-0.2.0-universal.apk',
          'url': 'https://example.com/Anilord-0.2.0-universal.apk',
          'size': 53000000,
          'sha256': _sha.toUpperCase(),
        },
      },
};

void main() {
  group('UpdateManifest', () {
    test('reads a published manifest', () {
      final UpdateManifest? manifest = UpdateManifest.tryParse(
        jsonDecode(jsonEncode(_manifest())),
      );

      expect(manifest, isNotNull);
      expect(manifest!.version, '0.2.0');
      expect(manifest.versionCode, 2);
      expect(manifest.assets['arm64-v8a']!.size, 23000000);
      expect(manifest.assets['arm64-v8a']!.sha256, _sha);
      // A digest published with capitals is normalised for comparison.
      expect(manifest.assets['universal']!.sha256, _sha);
      expect(manifest.notesFor('ar').additions, hasLength(1));
      expect(manifest.notesFor('en').fixes, isEmpty);
      // Arabic is a language with a region code on some devices.
      expect(manifest.notesFor('fr').additions, <String>['A new update card']);
    });

    test('rejects a document without a version or packages', () {
      expect(UpdateManifest.tryParse(<String, Object?>{}), isNull);
      expect(
        UpdateManifest.tryParse(<String, Object?>{
          'version': '0.2.0',
          'versionCode': 2,
          'apks': <String, Object?>{},
        }),
        isNull,
      );
      expect(
        UpdateManifest.tryParse(<String, Object?>{
          'version': '0.2.0',
          'versionCode': 'two',
          'apks': <String, Object?>{
            'universal': <String, Object?>{'name': 'a.apk', 'url': 'http://x'},
          },
        }),
        isNull,
      );
    });

    test('ignores a package that is not served over https', () {
      final UpdateManifest? manifest = UpdateManifest.tryParse(
        _manifest(
          apks: <String, Object?>{
            'universal': <String, Object?>{
              'name': 'Anilord-0.2.0-universal.apk',
              'url': 'http://example.com/Anilord-0.2.0-universal.apk',
              'size': 1,
              'sha256': _sha,
            },
          },
        ),
      );
      expect(manifest, isNull);
    });

    test('compares by build number, then by version name', () {
      final UpdateManifest manifest = UpdateManifest.tryParse(_manifest())!;

      expect(
        manifest.isNewerThan(version: '0.1.0', versionCode: 1),
        isTrue,
      );
      expect(
        manifest.isNewerThan(version: '0.2.0', versionCode: 2),
        isFalse,
      );
      expect(
        manifest.isNewerThan(version: '0.2.0', versionCode: 3),
        isFalse,
      );
      expect(
        manifest.isNewerThan(version: '0.10.0', versionCode: 1),
        isTrue,
      );
      expect(
        const UpdateManifest(
          version: '0.2.1',
          versionCode: 2,
          notes: <String, UpdateNotes>{},
          assets: <String, UpdateAsset>{
            'universal': UpdateAsset(
              name: 'a.apk',
              url: 'https://example.com/a.apk',
              size: 1,
              sha256: '',
            ),
          },
        ).isNewerThan(version: '0.2.0', versionCode: 2),
        isTrue,
      );
    });

    test('falls back to the universal package', () {
      final UpdateManifest manifest = UpdateManifest.tryParse(_manifest())!;
      final UpdateAsset? asset = manifest.deviceAsset;

      expect(asset, isNotNull);
      expect(
        <String>[
          'Anilord-0.2.0-arm64-v8a.apk',
          'Anilord-0.2.0-universal.apk',
        ],
        contains(asset!.name),
      );
    });
  });

  group('UpdateNotes', () {
    test('drops blank lines and keeps the published order', () {
      final UpdateNotes notes = UpdateNotes.parse(<String, Object?>{
        'additions': <String>[' first ', '', '  ', 'second'],
        'fixes': <String>[],
      });

      expect(notes.additions, <String>['first', 'second']);
      expect(notes.fixes, isEmpty);
      expect(notes.isEmpty, isFalse);
      expect(UpdateNotes.parse(null).isEmpty, isTrue);
    });
  });
}
