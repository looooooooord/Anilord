import 'package:anilord/core/constants/storage_keys.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/l10n/locale_controller.dart';
import 'package:anilord/core/router/app_router.dart';
import 'package:anilord/core/settings/content_preferences.dart';
import 'package:anilord/core/system/connectivity_status.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/theme/theme_controller.dart';
import 'package:anilord/core/utils/preferences.dart';
import 'package:anilord/core/widgets/content_kind_chooser.dart';
import 'package:anilord/core/widgets/permission_sheet.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:anilord/features/entry/presentation/widgets/entry_step_indicator.dart';
import 'package:anilord/features/notifications/data/notification_settings_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The four first-run pages inside the persistent entry stage: language,
/// appearance, content and notifications. Only the content area changes.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  int _index = 0;
  int _direction = 1;
  bool _finishing = false;

  static const int _last = 3;

  bool get _canContinue {
    if (_index != 2) return true;
    return !ref.read(contentPreferencesProvider).isEmpty;
  }

  void _goTo(int index) {
    if (index == _index) return;
    _direction = index > _index ? 1 : -1;
    setState(() => _index = index);
  }

  Future<void> _next() async {
    if (!_canContinue) return;
    if (_index < _last) {
      _goTo(_index + 1);
      return;
    }
    await _finish();
  }

  void _back() {
    if (_index == 0) return;
    _goTo(_index - 1);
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
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final double dx = _direction * (rtl ? -1 : 1) * AppMotion.tabShift;

    return AuthScaffold(
      showBack: _index > 0,
      onBack: _finishing ? null : _back,
      children: <Widget>[
        EntryStepIndicator(
          value: _index + 1,
          total: _last + 1,
          label: l10n.stepOf(_index + 1, _last + 1),
        ),
        const SizedBox(height: AppSpacing.lg),
        ClipRect(
          child: AnimatedSize(
            duration: AppDurations.normal,
            curve: AppCurves.standard,
            alignment: AlignmentDirectional.topCenter,
            child: AnimatedSwitcher(
              duration: AppDurations.normal,
              switchInCurve: const Interval(0.5, 1, curve: Curves.easeOut),
              switchOutCurve: const Interval(0, 0.5, curve: Curves.easeIn),
              layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
                alignment: AlignmentDirectional.topCenter,
                children: <Widget>[...previous, ?current],
              ),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset(dx / 160, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<int>(_index),
                child: switch (_index) {
                  0 => const _LanguagePage(),
                  1 => const _AppearancePage(),
                  2 => const _ContentPage(),
                  _ => const _NotificationsPage(),
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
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
              child: Text(_index == _last ? l10n.setupStart : l10n.setupNext),
            ),
          ],
        ),
      ],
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
    return Column(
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
                      AppIcons.checkBold,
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
            onTap: () => ref
                .read(localeControllerProvider.notifier)
                .select(const Locale('ar')),
          ),
          _ChoiceCard(
            label: l10n.languageEnglish,
            selected: current == 'en',
            onTap: () => ref
                .read(localeControllerProvider.notifier)
                .select(const Locale('en')),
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
            icon: AppIcons.circleHalf,
            onTap: () async {
              await ref.read(amoledModeProvider.notifier).setEnabled(false);
              await ref
                  .read(themeControllerProvider.notifier)
                  .select(AppThemeMode.system);
            },
          ),
          _ChoiceCard(
            label: l10n.themeLight,
            selected: mode == AppThemeMode.light,
            icon: AppIcons.sun,
            onTap: () async {
              await ref.read(amoledModeProvider.notifier).setEnabled(false);
              await ref
                  .read(themeControllerProvider.notifier)
                  .select(AppThemeMode.light);
            },
          ),
          _ChoiceCard(
            label: l10n.themeDark,
            selected: mode == AppThemeMode.dark && !amoled,
            icon: AppIcons.moon,
            onTap: () async {
              await ref.read(amoledModeProvider.notifier).setEnabled(false);
              await ref
                  .read(themeControllerProvider.notifier)
                  .select(AppThemeMode.dark);
            },
          ),
          _ChoiceCard(
            label: l10n.setupBlack,
            selected: mode == AppThemeMode.dark && amoled,
            icon: AppIcons.moonStars,
            onTap: () async {
              await ref
                  .read(themeControllerProvider.notifier)
                  .select(AppThemeMode.dark);
              await ref.read(amoledModeProvider.notifier).setEnabled(true);
            },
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

    return _PageFrame(
      title: l10n.setupContentTitle,
      child: ContentKindChooser(
        selected: prefs.kinds,
        onChanged: controller.select,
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
    final bool offline = ref.watch(offlineProvider);

    return _PageFrame(
      title: l10n.setupNotificationsTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ChoiceCard(
            label: l10n.setupNotificationsCard,
            icon: AppIcons.bell,
            selected: enabled,
            onTap: () => ref
                .read(notificationSettingsProvider.notifier)
                .setNewEpisodes(!enabled),
          ),
          Text(
            l10n.setupLater,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          // The permissions are asked here, inside the first run, so the app
          // never opens a card over the first tab once the user is inside.
          OutlinedButton.icon(
            onPressed: offline
                ? null
                : () => PermissionSheet.show(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillShape,
              ),
            ),
            icon: const Icon(AppIcons.shieldCheck, size: 18),
            label: Text(
              l10n.setupPermissionsAction,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
