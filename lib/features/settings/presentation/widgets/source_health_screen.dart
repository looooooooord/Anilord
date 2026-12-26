import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/sources/health/source_health.dart';
import 'package:anilord/core/theme/app_icons.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The hidden «فحص المصادر» page: a short live check per remaining catalogue,
/// labelled only «مصدر 1» and «مصدر 2», with timings and a copyable report.
class SourceHealthScreen extends ConsumerStatefulWidget {
  const SourceHealthScreen({super.key});

  @override
  ConsumerState<SourceHealthScreen> createState() => _SourceHealthScreenState();
}

class _SourceHealthScreenState extends ConsumerState<SourceHealthScreen> {
  bool _running = false;
  SourceHealthReport? _report;

  Future<void> _run() async {
    if (_running) return;
    setState(() => _running = true);
    try {
      final SourceHealthReport report = await ref
          .read(sourceHealthCheckerProvider)
          .run();
      if (!mounted) return;
      setState(() {
        _report = report;
        _running = false;
      });
    } on Object {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _copy() async {
    final SourceHealthReport? report = _report;
    final AppLocalizations l10n = AppLocalizations.of(context);
    if (report == null) {
      AppToast.show(context, l10n.sourceHealthEmpty);
      return;
    }
    await Clipboard.setData(ClipboardData(text: report.toText()));
    if (mounted) AppToast.success(context, l10n.sourceHealthCopied);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SourceHealthReport? report = _report;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.sourceHealthTitle),
        actions: <Widget>[
          IconButton(
            onPressed: report == null ? null : _copy,
            tooltip: l10n.sourceHealthCopy,
            icon: const Icon(AppIcons.export),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: <Widget>[
            Text(
              l10n.sourceHealthHint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: _running ? null : _run,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppSizes.buttonHeight),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillShape,
                ),
              ),
              child: Text(l10n.sourceHealthRun),
            ),
            const SizedBox(height: AppSpacing.md),
            if (report == null)
              Text(
                l10n.sourceHealthEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  borderRadius: AppRadii.largeShape,
                ),
                child: SelectableText(
                  report.toText(),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
