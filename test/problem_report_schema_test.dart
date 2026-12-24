import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/features/settings/domain/problem_report.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RULES-01 shared report schema', () {
    test('stores stable machine values and localized labels exist', () {
      final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
      final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
      final List<String> labels = <String>[
        ar.reportProblemTypePlayback,
        ar.reportProblemTypeQuality,
        ar.reportProblemTypeSubtitles,
        ar.reportProblemTypeAudioSync,
        ar.reportProblemTypeWrongInfo,
        ar.reportProblemTypeOther,
        en.reportProblemTypePlayback,
        en.reportProblemTypeQuality,
        en.reportProblemTypeSubtitles,
        en.reportProblemTypeAudioSync,
        en.reportProblemTypeWrongInfo,
        en.reportProblemTypeOther,
      ];
      for (final String label in labels) {
        expect(label.trim(), isNotEmpty);
      }
      expect(ProblemReportType.badQuality.wireValue, 'bad_quality');
      expect(ProblemReportType.fromWire('bad_quality'), ProblemReportType.badQuality);
      expect(ProblemReportType.fromWire('جودة سيئة'), isNull);
    });

    test('maps remaining source ids to an opaque index and never stores the id', () {
      expect(ProblemReportSchema.opaqueSourceIndex('catalogue'), 1);
      expect(ProblemReportSchema.opaqueSourceIndex('cartoon-sp'), 2);
      expect(ProblemReportSchema.opaqueSourceIndex('removed'), 1);
      expect(ProblemReportSchema.opaqueSourceIndex('unknown-host'), 1);
    });

    test('draft writes only allowed keys and omits absent values', () {
      const ProblemReportDraft draft = ProblemReportDraft(
        type: ProblemReportType.badQuality,
        uid: 'alice',
        note: ' blurry ',
        animeTitle: 'One Piece',
        episodeNumber: 3,
        sourceIndex: 2,
        serverIndex: 1,
        appVersion: '1.2.3',
        deviceModel: 'android',
        osVersion: 'Android 15',
      );
      final Map<String, Object?> fields = draft.toFields();
      expect(fields.keys.every(ProblemReportSchema.allowedKeys.contains), isTrue);
      expect(fields['type'], 'bad_quality');
      expect(fields['note'], 'blurry');
      expect(fields['sourceIndex'], 2);
      expect(fields.containsKey('sourceId'), isFalse);
      expect(fields.containsKey('androidVersion'), isFalse);
      expect(fields.containsKey('createdAt'), isFalse);

      final Map<String, Object?> minimal = const ProblemReportDraft(
        type: ProblemReportType.other,
        uid: 'alice',
      ).toFields();
      expect(minimal.keys.toSet(), <String>{'type', 'uid'});
    });

    test('clips long values and validates integer ranges', () {
      final Map<String, Object?> fields = ProblemReportDraft(
        type: ProblemReportType.playback,
        uid: 'alice',
        note: 'x' * 600,
        animeTitle: 't' * 250,
        episodeNumber: 0,
        sourceIndex: 9,
        serverIndex: 99,
        appVersion: 'v' * 40,
        deviceModel: 'd' * 100,
        osVersion: 'o' * 100,
      ).toFields();
      expect((fields['note']! as String).length, ProblemReportSchema.maxNoteLength);
      expect((fields['animeTitle']! as String).length, ProblemReportSchema.maxTitleLength);
      expect((fields['appVersion']! as String).length, ProblemReportSchema.maxAppVersionLength);
      expect((fields['deviceModel']! as String).length, ProblemReportSchema.maxDeviceLength);
      expect((fields['osVersion']! as String).length, ProblemReportSchema.maxDeviceLength);
      expect(fields.containsKey('episodeNumber'), isFalse);
      expect(fields.containsKey('sourceIndex'), isFalse);
      expect(fields.containsKey('serverIndex'), isFalse);
    });
  });
}
