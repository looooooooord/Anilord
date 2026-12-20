import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/config/source_config.dart';
import 'package:anilord/core/sources/config/source_config_provider.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/app_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the interface needs to prompt for an update, if anything.
class AppUpdate {
  const AppUpdate({
    required this.version,
    required this.mandatory,
    required this.url,
  });

  final String version;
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
    mandatory: false,
    url: config.releaseUrl ?? kReleasesUrl,
  );
});

/// Watches the update requirement and presents one clean sheet. A mandatory
/// update cannot be dismissed; the regular one can be postponed once per
/// version.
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
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String dialogTitle = update.mandatory
        ? l10n.updateRequiredTitle
        : l10n.newVersionTitle;
    final String dialogBody = update.mandatory
        ? l10n.updateRequiredBody(update.version)
        : l10n.updateAvailableBody(update.version);
    final bool? install = await AppSheets.dialog<bool>(
      context,
      title: dialogTitle,
      message: dialogBody,
      dismissible: !update.mandatory,
      secondaryLabel: update.mandatory ? null : l10n.updateLaterAction,
      secondaryValue: false,
      primaryLabel: l10n.updateNowAction,
      primaryValue: true,
    );
    _showing = false;
    if (!mounted) return;
    if (install == true) {
      final Uri? uri = Uri.tryParse(update.url);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      // A mandatory update stays on screen until the user updates.
      if (update.mandatory && mounted) await _present(update);
      return;
    }
    if (!update.mandatory) {
      await ref
          .read(sharedPreferencesProvider)
          .setString(StorageKeys.updateDismissedVersion, update.version);
      ref.invalidate(appUpdateProvider);
    }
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
