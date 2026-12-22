import 'dart:async';

import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/router/app_navigator.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/config/source_config_provider.dart';
import 'package:anilord/core/updates/app_update_sheet.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/features/notifications/data/notification_inbox.dart';
import 'package:anilord/features/notifications/data/notification_service.dart';
import 'package:anilord/features/notifications/domain/app_notification.dart';
import 'package:anilord/features/settings/data/app_update_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the interface needs to prompt for an update, if anything.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.currentVersion,
    required this.mandatory,
    required this.url,
  });

  final String version;

  /// The version the device runs now, shown next to [version].
  final String currentVersion;
  final bool mandatory;
  final String url;
}

/// Compares two `major.minor.patch` versions; a negative result means [a] is
/// older than [b].
int compareVersions(String a, String b) {
  List<int> parse(String value) => <int>[
    for (final String part in value.split('.'))
      int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
  ];
  final List<int> left = parse(a);
  final List<int> right = parse(b);
  for (int index = 0; index < 3; index++) {
    final int l = index < left.length ? left[index] : 0;
    final int r = index < right.length ? right[index] : 0;
    if (l != r) return l.compareTo(r);
  }
  return 0;
}

/// The published release version, kept for a few minutes so the start-up and
/// the manual check do not both call the repository.
String? _publishedVersion;
DateTime? _publishedAt;

Future<String?> _latestPublishedVersion() async {
  final DateTime now = DateTime.now();
  final DateTime? at = _publishedAt;
  if (at != null && now.difference(at) < const Duration(minutes: 10)) {
    return _publishedVersion;
  }
  final AppRelease? release = await AppUpdateService.instance
      .latestRelease()
      .timeout(const Duration(seconds: 8), onTimeout: () => null);
  _publishedAt = now;
  _publishedVersion = release?.version;
  return _publishedVersion;
}

/// Resolves the configuration's version fields and the published release
/// against the installed build.
///
/// The published release wins when it is later than the configuration, so a
/// build that is out stays announced even before the configuration catches up.
final appUpdateProvider = FutureProvider<AppUpdate?>((ref) async {
  final SourceConfig config = ref.watch(sourceConfigProvider);

  String? target = config.latestAppVersion;
  final String? published = await _latestPublishedVersion();
  if (published != null &&
      (target == null || compareVersions(published, target) > 0)) {
    target = published;
  }
  if (target == null) return null;

  final PackageInfo info = await PackageInfo.fromPlatform();
  final String current = info.version.isEmpty ? '0.0.0' : info.version;

  final String? minimum = config.minAppVersion;
  if (minimum != null && compareVersions(current, minimum) < 0) {
    return AppUpdate(
      version: target,
      currentVersion: current,
      mandatory: true,
      url: config.releaseUrl ?? kReleasesUrl,
    );
  }
  if (compareVersions(current, target) >= 0) return null;

  final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
  if (prefs.getString(StorageKeys.updateDismissedVersion) == target) {
    return null;
  }
  return AppUpdate(
    version: target,
    currentVersion: current,
    mandatory: false,
    url: config.releaseUrl ?? kReleasesUrl,
  );
});

/// Watches the update requirement and presents one clean card at app start.
///
/// The card shows the logo, both versions, the size, the short highlights and
/// a download bar with a real percentage. It is shown once per version, and
/// the shade gets one notification about it, also once per version. A
/// mandatory update cannot be dismissed.
class AppUpdateGate extends ConsumerStatefulWidget {
  const AppUpdateGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  bool _showing = false;

  /// The popup is pushed from the navigator's overlay: the gate itself sits
  /// above the navigator, where no popup can be pushed.
  Future<BuildContext?> _waitForHost() async {
    for (int attempt = 0; attempt < 40; attempt++) {
      final BuildContext? overlay = appNavigatorKey.currentState?.overlay?.context;
      if (overlay != null) return overlay;
      if (!mounted) return null;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return null;
  }

  Future<void> _present(AppUpdate update) async {
    if (_showing || !mounted) return;
    _showing = true;
    // Read now: the dialog needs the strings after several awaits.
    final AppLocalizations l10n = AppLocalizations.of(context);
    AppUpdateOutcome? outcome;
    try {
      final AppRelease? release = await AppUpdateService.instance
          .releaseForVersion(update.version);
      if (!mounted) return;
      await _announce(update, l10n);
      if (!mounted) return;
      if (await _waitForHost() == null || !mounted) return;
      outcome = await AppUpdateSheet.show(update: update, release: release);
    } on Object {
      // A missing navigator or a failed lookup simply tries again later.
    } finally {
      _showing = false;
    }
    if (!mounted || outcome == null) return;

    if (update.mandatory) {
      // A mandatory update stays on screen until the installer was opened.
      if (outcome != AppUpdateOutcome.installed) unawaited(_present(update));
      return;
    }
    if (outcome == AppUpdateOutcome.later ||
        outcome == AppUpdateOutcome.dismissed) {
      await ref
          .read(sharedPreferencesProvider)
          .setString(StorageKeys.updateDismissedVersion, update.version);
      ref.invalidate(appUpdateProvider);
    }
  }

  /// One notification in the shade and one row in the in-app centre, for a
  /// version that was not announced before.
  Future<void> _announce(AppUpdate update, AppLocalizations l10n) async {
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(StorageKeys.updateNotifiedVersion) == update.version) {
      return;
    }
    await prefs.setString(StorageKeys.updateNotifiedVersion, update.version);

    final String title = l10n.updateNotificationTitle;
    final String body = l10n.updateNotificationBody(update.version);

    if (!NotificationService.instance.isReady) {
      try {
        await NotificationService.instance.initialize(
          episodesChannelName: l10n.notificationNewEpisodesChannel,
          libraryChannelName: l10n.notificationLibraryChannel,
          downloadsChannelName: l10n.downloadNotificationChannel,
          updatesChannelName: l10n.updateNotificationChannel,
        );
      } on Object {
        // The card on screen still tells the user.
      }
    }
    await NotificationService.instance.showAppUpdate(title: title, body: body);
    await addToNotificationInbox(
      prefs,
      AppNotification(
        id: 'app-update:${update.version}',
        kind: AppNotificationKind.appUpdate,
        title: title,
        body: body,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppUpdate?>>(appUpdateProvider, (
      AsyncValue<AppUpdate?>? previous,
      AsyncValue<AppUpdate?> next,
    ) {
      final AppUpdate? update = next.asData?.value;
      if (update == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _present(update));
    });
    return widget.child;
  }
}
