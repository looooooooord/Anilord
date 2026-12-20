import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/snapshot_transition.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

/// The four first-run pages: language, appearance, content and notifications.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final PageController _pages = PageController();
  int _index = 0;
  bool _finishing = false;

  static const int _last = 3;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  bool get _canContinue {
    if (_index != 2) return true;
    return !ref.read(contentPreferencesProvider).isEmpty;
  }

  Future<void> _next() async {
    if (!_canContinue) return;
    if (_index < _last) {
      await _pages.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: AppCurves.standard,
      );
      return;
    }
    await _finish();
  }

  Future<void> _back() async {
    if (_index == 0) return;
    await _pages.previousPage(
      duration: const Duration(milliseconds: 320),
      curve: AppCurves.standard,
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(StorageKeys.setupDone, true);
    if (!mounted) return;
    final bool signedIn =
        ref.read(authControllerProvider).asData?.value != null;
    context.go(signedIn ? AppRoutes.latest : AppRoutes.signIn);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            const SizedBox(height: AppSpacing.lg),
            Hero(
              tag: 'app-mark',
              child: Image.asset(
                'assets/branding/splash_mark.png',
                width: 64,
                height: 64,
                filterQuality: FilterQuality.high,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SmoothPageIndicator(
              controller: _pages,
              count: _last + 1,
              effect: ExpandingDotsEffect(
                activeDotColor: scheme.primary,
                dotColor: scheme.onSurfaceVariant.withValues(alpha: 0.24),
                dotHeight: 5,
                dotWidth: 5,
                expansionFactor: 3,
                spacing: 4,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (int value) => setState(() => _index = value),
                children: const <Widget>[
                  _LanguagePage(),
                  _AppearancePage(),
                  _ContentPage(),
                  _NotificationsPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Row(
                children: <Widget>[
                  if (_index > 0)
                    TextButton(
                      onPressed: _finishing ? null : _back,
                      child: Text(l10n.setupBack),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _finishing || !_canContinue ? null : _next,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 48),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.pillShape,
                      ),
                      textStyle: theme.textTheme.labelLarge,
                    ),
                    child: Text(
                      _index == _last ? l10n.setupStart : l10n.setupNext,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          child,
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : scheme.surfaceContainerLow,
        borderRadius: AppRadii.largeShape,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.largeShape,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              borderRadius: AppRadii.largeShape,
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : scheme.outlineVariant.withValues(alpha: 0.5),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                AnimatedScale(
                  duration: const Duration(milliseconds: 180),
                  scale: selected ? 1 : 0,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      PhosphorIconsBold.check,
                      size: 11,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguagePage extends ConsumerWidget {
  const _LanguagePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String current = ref.watch(localeControllerProvider).languageCode;
    return _PageFrame(
      title: l10n.setupLanguageTitle,
      child: Column(
        children: <Widget>[
          _ChoiceCard(
            label: l10n.languageArabic,
            selected: current == 'ar',
            onTap: () => SnapshotTransition.run(
              context,
              mode: SnapshotRevealMode.fade,
              apply: () => ref
                  .read(localeControllerProvider.notifier)
                  .select(const Locale('ar')),
            ),
          ),
          _ChoiceCard(
            label: l10n.languageEnglish,
            selected: current == 'en',
            onTap: () => SnapshotTransition.run(
              context,
              mode: SnapshotRevealMode.fade,
              apply: () => ref
                  .read(localeControllerProvider.notifier)
                  .select(const Locale('en')),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppearancePage extends ConsumerWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppThemeMode mode = ref.watch(themeControllerProvider);
    final bool amoled = ref.watch(amoledModeProvider);

    return _PageFrame(
      title: l10n.setupAppearanceTitle,
      child: Column(
        children: <Widget>[
          _ChoiceCard(
            label: l10n.themeSystem,
            selected: mode == AppThemeMode.system,
            icon: PhosphorIconsRegular.circleHalf,
            onTap: () => SnapshotTransition.run(
              context,
              apply: () async {
                await ref.read(amoledModeProvider.notifier).setEnabled(false);
                await ref
                    .read(themeControllerProvider.notifier)
                    .select(AppThemeMode.system);
              },
            ),
          ),
          _ChoiceCard(
            label: l10n.themeLight,
            selected: mode == AppThemeMode.light,
            icon: PhosphorIconsRegular.sun,
            onTap: () => SnapshotTransition.run(
              context,
              apply: () async {
                await ref.read(amoledModeProvider.notifier).setEnabled(false);
                await ref
                    .read(themeControllerProvider.notifier)
                    .select(AppThemeMode.light);
              },
            ),
          ),
          _ChoiceCard(
            label: l10n.themeDark,
            selected: mode == AppThemeMode.dark && !amoled,
            icon: PhosphorIconsRegular.moon,
            onTap: () => SnapshotTransition.run(
              context,
              apply: () async {
                await ref.read(amoledModeProvider.notifier).setEnabled(false);
                await ref
                    .read(themeControllerProvider.notifier)
                    .select(AppThemeMode.dark);
              },
            ),
          ),
          _ChoiceCard(
            label: l10n.setupBlack,
            selected: mode == AppThemeMode.dark && amoled,
            icon: PhosphorIconsRegular.moonStars,
            onTap: () => SnapshotTransition.run(
              context,
              apply: () async {
                await ref
                    .read(themeControllerProvider.notifier)
                    .select(AppThemeMode.dark);
                await ref.read(amoledModeProvider.notifier).setEnabled(true);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ContentPage extends ConsumerWidget {
  const _ContentPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ContentPreferences prefs = ref.watch(contentPreferencesProvider);
    final ContentPreferencesController controller = ref.read(
      contentPreferencesProvider.notifier,
    );
    final bool all = prefs.kinds.length == ContentKind.values.length;

    void selectKind(ContentKind kind) {
      if (all) {
        controller.select(<ContentKind>{kind});
      } else if (prefs.kinds.contains(kind)) {
        final Set<ContentKind> next = <ContentKind>{...prefs.kinds}
          ..remove(kind);
        if (next.isEmpty) return;
        controller.select(next);
      } else {
        controller.select(<ContentKind>{...prefs.kinds, kind});
      }
    }

    return _PageFrame(
      title: l10n.setupContentTitle,
      child: Column(
        children: <Widget>[
          _ChoiceCard(
            label: l10n.contentAll,
            icon: PhosphorIconsRegular.squaresFour,
            selected: all,
            onTap: () =>
                controller.select(<ContentKind>{...ContentKind.values}),
          ),
          _ChoiceCard(
            label: l10n.contentAnime,
            icon: PhosphorIconsRegular.television,
            selected: prefs.kinds.contains(ContentKind.anime),
            onTap: () => selectKind(ContentKind.anime),
          ),
          _ChoiceCard(
            label: l10n.contentDubbed,
            icon: PhosphorIconsRegular.translate,
            selected: prefs.kinds.contains(ContentKind.dubbed),
            onTap: () => selectKind(ContentKind.dubbed),
          ),
          _ChoiceCard(
            label: l10n.contentCartoons,
            icon: PhosphorIconsRegular.paintBrush,
            selected: prefs.kinds.contains(ContentKind.cartoons),
            onTap: () => selectKind(ContentKind.cartoons),
          ),
        ],
      ),
    );
  }
}

class _NotificationsPage extends ConsumerWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool enabled = ref.watch(notificationSettingsProvider).newEpisodes;

    return _PageFrame(
      title: l10n.setupNotificationsTitle,
      child: Column(
        children: <Widget>[
          _ChoiceCard(
            label: l10n.setupNotificationsCard,
            icon: PhosphorIconsRegular.bell,
            selected: enabled,
            onTap: () => ref
                .read(notificationSettingsProvider.notifier)
                .setNewEpisodes(!enabled),
          ),
          Text(
            l10n.setupLater,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
