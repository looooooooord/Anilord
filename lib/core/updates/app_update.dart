import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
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

/// Resolves the configuration's version fields against the installed build.
final appUpdateProvider = FutureProvider<AppUpdate?>((ref) async {
  final SourceConfig config = ref.watch(sourceConfigProvider);
  final String? latest = config.latestAppVersion;
  if (latest == null) return null;

  final PackageInfo info = await PackageInfo.fromPlatform();
  final String current = info.version.isEmpty ? '0.0.0' : info.version;

  final String? minimum = config.minAppVersion;
  if (minimum != null && compareVersions(current, minimum) < 0) {
    return AppUpdate(
      version: latest,
      currentVersion: current,
      mandatory: true,
      url: config.releaseUrl ?? kReleasesUrl,
    );
  }
  if (compareVersions(current, latest) >= 0) return null;

  final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
  if (prefs.getString(StorageKeys.updateDismissedVersion) == latest) {
    return null;
  }
  return AppUpdate(
    version: latest,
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

  Future<void> _present(AppUpdate update) async {
    if (_showing || !mounted) return;
    _showing = true;
    final AppRelease? release = await AppUpdateService.instance
        .releaseForVersion(update.version);
    if (!mounted) {
      _showing = false;
      return;
    }
    await _announce(update);
    if (!mounted) {
      _showing = false;
      return;
    }
    final AppUpdateOutcome outcome = await AppUpdateSheet.show(
      context,
      update: update,
      release: release,
    );
    _showing = false;
    if (!mounted) return;

    if (update.mandatory) {
      // A mandatory update stays on screen until the installer was opened.
      if (outcome != AppUpdateOutcome.installed) await _present(update);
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
  Future<void> _announce(AppUpdate update) async {
    if (!mounted) return;
    final SharedPreferences prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString(StorageKeys.updateNotifiedVersion) == update.version) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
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
