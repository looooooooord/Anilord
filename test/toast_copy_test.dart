import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every message the bottom toast may show, grouped by feature.
///
/// The list is the catalog: a toast in the app has to use one of these keys,
/// and the checks below keep them short, calm and free of technical noise.
const Map<String, List<String>> toastCatalog = <String, List<String>>{
  'library': <String>[
    'libraryAddedTo',
    'libraryRemoved',
    'libraryMoved',
    'continueRemoved',
    'actionFailed',
    'librarySaveFailed',
  ],
  'notifications': <String>['notificationDeleted', 'notificationsDenied'],
  'downloads': <String>[
    'downloadStarted',
    'downloadDeleted',
    'downloadPausedAll',
    'downloadRemoved',
    'downloadOfflineReady',
    'downloadStartFailed',
  ],
  'settings': <String>[
    'cacheCleared',
    'upToDate',
    'updateCheckFailed',
    'changelogEmpty',
    'settingsResetDone',
    'diagnosticsCleared',
    'diagnosticsEmpty',
    'diagnosticsExportFailed',
    'sourceHealthCopied',
    'sourceHealthEmpty',
  ],
  'profile': <String>[
    'profileSaved',
    'photoRemoved',
    'photoTooLarge',
    'avatarPickFailed',
    'birthDateLockedToast',
    'countryLockedToast',
    'displayNameUpdated',
    'usernameUpdated',
    'passwordUpdated',
    'providerLinked',
    'providerUnlinked',
    'accountDeleted',
  ],
  'auth': <String>[
    'googleSignedIn',
    'googleCancelledToast',
    'emailVerificationSent',
    'emailVerificationDone',
    'emailVerificationChangeSent',
  ],
  'content': <String>['titleCopied', 'adultLockedToast'],
  'player': <String>['screenshotSaved', 'screenshotFailed'],
  'report': <String>[
    'reportProblemSuccess',
    'reportProblemFailed',
    'reportProblemLimitReached',
    'reportProblemSignInRequired',
  ],
  'failure categories': <String>[
    'toastOffline',
    'toastTimeout',
    'toastSourceDown',
    'toastPermission',
    'toastQuota',
    'toastNotFound',
    'toastUnknown',
  ],
  'actions': <String>['undo', 'retry', 'toastRetry', 'shareAction'],
};

const int maxWords = 7;
const int maxCharacters = 48;

const List<String> forbiddenPatterns = <String>[
  'http',
  'www.',
  '.com',
  'Exception',
  'error:',
  'null',
  'catalogue',
  'cartoon',
  '.source',
];

List<String> violations(String locale, String key, String value) {
  final List<String> problems = <String>[];
  final String trimmed = value.trim();
  if (trimmed.endsWith('.') ||
      trimmed.endsWith('!') ||
      trimmed.endsWith('؟') ||
      trimmed.endsWith('…')) {
    problems.add('ends with punctuation');
  }
  if (trimmed.contains('!')) problems.add('contains an exclamation mark');
  final List<String> words = trimmed
      .split(RegExp(r'\s+'))
      .where((String word) => word.isNotEmpty)
      .toList();
  if (words.length > maxWords) {
    problems.add('${words.length} words');
  }
  if (trimmed.length > maxCharacters) {
    problems.add('${trimmed.length} characters');
  }
  for (final String pattern in forbiddenPatterns) {
    if (trimmed.toLowerCase().contains(pattern.toLowerCase())) {
      problems.add('contains "$pattern"');
    }
  }
  for (final int rune in trimmed.runes) {
    if (rune >= 0x1F000) problems.add('contains an emoji');
  }
  if (problems.isEmpty) return <String>[];
  return <String>['$locale $key "$trimmed": ${problems.join(', ')}'];
}

void main() {
  Map<String, String> read(String path) {
    final Map<String, dynamic> json =
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    return <String, String>{
      for (final MapEntry<String, dynamic> entry in json.entries)
        if (!entry.key.startsWith('@') && entry.value is String)
          entry.key: entry.value as String,
    };
  }

  final Map<String, String> ar = read('lib/core/l10n/app_ar.arb');
  final Map<String, String> en = read('lib/core/l10n/app_en.arb');

  test('every toast key exists in both languages', () {
    final List<String> missing = <String>[];
    for (final List<String> keys in toastCatalog.values) {
      for (final String key in keys) {
        if (!ar.containsKey(key)) missing.add('ar $key');
        if (!en.containsKey(key)) missing.add('en $key');
      }
    }
    expect(missing, isEmpty);
  });

  test('every toast message is short, calm and free of technical noise', () {
    final List<String> problems = <String>[];
    for (final List<String> keys in toastCatalog.values) {
      for (final String key in keys) {
        problems.addAll(violations('ar', key, ar[key] ?? ''));
        problems.addAll(violations('en', key, en[key] ?? ''));
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('no toast key is repeated between groups', () {
    final List<String> all = <String>[
      for (final List<String> keys in toastCatalog.values) ...keys,
    ];
    expect(all.length, all.toSet().length);
  });
}
