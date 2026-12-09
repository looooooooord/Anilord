import 'dart:io';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/theme/app_theme.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/widgets/app_scroll_behavior.dart';

/// The app a copy signed with another key gets instead of the real one.
///
/// It reads only the saved theme and language: no account, no network, no
/// notifications and no background work start behind it.
class UnofficialCopyApp extends ConsumerWidget {
  const UnofficialCopyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Locale locale = ref.watch(localeControllerProvider);
    final AppThemeMode themeMode = ref.watch(themeControllerProvider);
    final bool amoled = ref.watch(amoledModeProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (BuildContext context) =>
          AppLocalizations.of(context).appName,
      theme: AppTheme.light,
      darkTheme: amoled ? AppTheme.black : AppTheme.dark,
      themeMode: themeMode.themeMode,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      scrollBehavior: const AppScrollBehavior(),
      home: const UnofficialCopyScreen(),
    );
  }
}

/// A full screen that cannot be left except by closing the app.
class UnofficialCopyScreen extends StatelessWidget {
  const UnofficialCopyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool still = MediaQuery.disableAnimationsOf(context);

    final Widget content = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset(
                'assets/branding/logo_mark.png',
                height: 72,
                filterQuality: FilterQuality.medium,
              ),
              const SizedBox(height: AppSpacing.lg),
              Icon(
                PhosphorIconsRegular.warningCircle,
                size: 40,
                color: scheme.error,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.unofficialCopyMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              if (kReleasesPageUrl.isNotEmpty) ...<Widget>[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => _openReleases(context),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.pillShape,
                      ),
                      textStyle: theme.textTheme.labelLarge,
                    ),
                    child: Text(l10n.unofficialCopyDownload),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _exit,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadii.pillShape,
                    ),
                    textStyle: theme.textTheme.labelLarge,
                  ),
                  child: Text(l10n.unofficialCopyExit),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: still
              ? content
              : content
                    .animate()
                    .fadeIn(
                      duration: const Duration(milliseconds: 260),
                      curve: AppCurves.standard,
                    ),
        ),
      ),
    );
  }

  /// Opens the public release page in the browser, outside the app.
  Future<void> _openReleases(BuildContext context) async {
    final Uri uri = Uri.parse(kReleasesPageUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      // A device with no browser keeps the screen; the app stays closed.
    }
  }

  void _exit() {
    if (Platform.isAndroid || Platform.isIOS) {
      SystemNavigator.pop(animated: true);
    }
  }
}
