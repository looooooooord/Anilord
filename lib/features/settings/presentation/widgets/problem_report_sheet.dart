import 'dart:io';

import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/features/auth/presentation/auth_controller.dart';
import 'package:anilord/features/settings/domain/problem_report.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Collects a short problem description and stores it in Firestore using the
/// one shared report schema. The stored type is a stable machine value; the
/// interface shows localized labels.
class ProblemReportSheet extends ConsumerStatefulWidget {
  const ProblemReportSheet({
    super.key,
    this.animeTitle,
    this.episodeNumber,
    this.sourceId,
    this.serverIndex,
    this.initialType,
    this.initialNote,
  });

  final String? animeTitle;
  final int? episodeNumber;

  /// Internal source id; only its neutral opaque index is stored.
  final String? sourceId;
  final int? serverIndex;
  final ProblemReportType? initialType;
  final String? initialNote;

  @override
  ConsumerState<ProblemReportSheet> createState() => _ProblemReportSheetState();
}

class _ProblemReportSheetState extends ConsumerState<ProblemReportSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  late ProblemReportType _type =
      widget.initialType ?? ProblemReportType.playback;

  @override
  void initState() {
    super.initState();
    if (widget.initialNote != null && widget.initialNote!.isNotEmpty) {
      _controller.text = widget.initialNote!;
    }
  }

  static String _typeLabel(AppLocalizations l10n, ProblemReportType type) =>
      switch (type) {
        ProblemReportType.playback => l10n.reportProblemTypePlayback,
        ProblemReportType.badQuality => l10n.reportProblemTypeQuality,
        ProblemReportType.wrongSubtitles => l10n.reportProblemTypeSubtitles,
        ProblemReportType.audioSync => l10n.reportProblemTypeAudioSync,
        ProblemReportType.wrongInfo => l10n.reportProblemTypeWrongInfo,
        ProblemReportType.other => l10n.reportProblemTypeOther,
      };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String text = _controller.text.trim();
    final AppLocalizations l10n = AppLocalizations.of(context);

    // Client-side daily limit: 5 reports per day.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String today = DateTime.now().toIso8601String().substring(0, 10);
    final String key = 'problem_report_count_$today';
    final int count = prefs.getInt(key) ?? 0;
    if (count >= 5) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.reportProblemLimitReached)));
      }
      return;
    }

    final String? uid = ref.read(authControllerProvider).asData?.value?.id;
    if (uid == null || uid == 'guest' || uid.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.reportProblemSignInRequired)),
        );
      }
      return;
    }

    setState(() => _busy = true);
    try {
      PackageInfo? info;
      try {
        info = await PackageInfo.fromPlatform();
      } catch (_) {}
      final int? sourceIndex = widget.sourceId == null
          ? null
          : ProblemReportSchema.opaqueSourceIndex(widget.sourceId);
      final ProblemReportDraft draft = ProblemReportDraft(
        type: _type,
        uid: uid,
        note: text,
        animeTitle: widget.animeTitle,
        episodeNumber: widget.episodeNumber,
        sourceIndex: sourceIndex,
        serverIndex: widget.serverIndex,
        appVersion: info?.version,
        deviceModel: Platform.operatingSystem,
        osVersion: Platform.operatingSystemVersion,
      );
      await FirebaseFirestore.instance
          .collection(ProblemReportSchema.collection)
          .add(<String, Object?>{
            ...draft.toFields(),
            'createdAt': FieldValue.serverTimestamp(),
          });
      await prefs.setInt(key, count + 1);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.reportProblemSuccess)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.reportProblemFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                  borderRadius: AppRadii.pillShape,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.reportProblemTitle,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final ProblemReportType type in ProblemReportType.values)
                  ChoiceChip(
                    label: Text(_typeLabel(l10n, type)),
                    selected: _type == type,
                    onSelected: (_) => setState(() => _type = type),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _controller,
              maxLines: 4,
              maxLength: 500,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: l10n.reportProblemHint,
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.5 : 0.55,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadii.largeShape,
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.reportProblemSubmit),
            ),
          ],
        ),
      ),
    );
  }
}
