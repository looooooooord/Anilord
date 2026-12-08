import 'dart:io';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import 'package:anilord/core/format/app_numbers.dart';
import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/theme/app_tokens.dart';
import 'package:anilord/core/updates/update_downloader.dart';
import 'package:anilord/core/updates/update_manifest.dart';
import 'package:anilord/core/updates/update_service.dart';
import 'package:anilord/core/widgets/app_sheet.dart';

/// Why the last attempt stopped, so the card can name it in the reader's
/// language and offer the right next step.
enum _UpdateProblem {
  none,
  connection,
  storage,
  download,
  corrupted,
  installBlocked,
  installer,
}

enum _UpdateStage { details, downloading, paused, verifying, installing, done }

/// The floating update card: what is new, the size, and one button that
/// downloads, verifies and hands the package to the system installer.
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({required this.check, this.mandatory = false, super.key});

  final UpdateCheck check;

  /// A mandatory update cannot be postponed or dismissed.
  final bool mandatory;

  static Future<void> show(
    BuildContext context,
    UpdateCheck check, {
    bool mandatory = false,
  }) {
    return AppSheets.centered<void>(
      context,
      dismissible: !mandatory,
      builder: (BuildContext context) =>
          UpdateSheet(check: check, mandatory: mandatory),
    );
  }

  /// The same notes as a read-only card, for the changelog row.
  static Future<void> showNotes(
    BuildContext context, {
    required String version,
    required UpdateNotes notes,
  }) {
    return AppSheets.centered<void>(
      context,
      builder: (BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _Header(
              title: AppLocalizations.of(context).updateSheetTitle(version),
              subtitle: null,
              onClose: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: AppSpacing.md),
            _Notes(notes: notes),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: Text(AppLocalizations.of(context).permissionsLater),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  final UpdateDownloader _downloader = UpdateDownloader();

  _UpdateStage _stage = _UpdateStage.details;
  _UpdateProblem _problem = _UpdateProblem.none;
  File? _file;
  double _progress = 0;
  int _received = 0;
  int _total = 0;

  UpdateAsset get _asset => widget.check.asset;

  @override
  void dispose() {
    _downloader.cancel();
    super.dispose();
  }

  void _set(VoidCallback change) {
    if (!mounted) return;
    setState(change);
  }

  Directory? _directory;

  Future<Directory> _updateDirectory() async {
    final Directory cached = await getTemporaryDirectory();
    final Directory directory = Directory('${cached.path}/updates');
    _directory ??= directory;
    return directory;
  }

  Future<void> _start({required bool resume}) async {
    if (_stage == _UpdateStage.downloading) return;

    // An install that was blocked on the system permission leaves a verified
    // package behind: open the installer again instead of downloading it.
    if (_problem == _UpdateProblem.installBlocked ||
        _problem == _UpdateProblem.installer) {
      final File? existing = _file;
      if (existing != null && await existing.exists()) {
        final int length = await existing.length();
        if (_asset.size == 0 || length == _asset.size) {
          _set(() {
            _problem = _UpdateProblem.none;
            _stage = _UpdateStage.installing;
          });
          await _install(existing);
          return;
        }
      }
    }

    final Directory directory = await _updateDirectory();
    // Old packages for other architectures are never needed again.
    await UpdateDownloader.cleanUp(directory, keep: _asset.name);

    final File target = File('${directory.path}/${_asset.name}');
    if (!resume && await target.exists()) {
      try {
        await target.delete();
      } on FileSystemException {
        // Rewriting the file is enough if deleting it is not allowed.
      }
    }
    _file = target;

    _set(() {
      _stage = _UpdateStage.downloading;
      _problem = _UpdateProblem.none;
      _progress = 0;
      _received = 0;
      _total = _asset.size;
    });

    try {
      await _downloader.download(
        _asset,
        target: target,
        onProgress: (int received, int total) => _set(() {
          _received = received;
          if (total > 0) _total = total;
          _progress = total > 0
              ? (received / total).clamp(0.0, 1.0)
              : 0.0;
        }),
      );
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        _set(() => _stage = _UpdateStage.paused);
        return;
      }
      _set(() {
        _stage = _UpdateStage.details;
        _problem = error.type == DioExceptionType.connectionError ||
                error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.receiveTimeout
            ? _UpdateProblem.connection
            : _UpdateProblem.download;
      });
      return;
    } on FileSystemException catch (error) {
      final bool full =
          error.osError?.errorCode == 28 ||
          error.message.toLowerCase().contains('no space');
      _set(() {
        _stage = _UpdateStage.details;
        _problem = full ? _UpdateProblem.storage : _UpdateProblem.download;
      });
      return;
    } on Object {
      _set(() {
        _stage = _UpdateStage.details;
        _problem = _UpdateProblem.download;
      });
      return;
    }

    _set(() {
      _stage = _UpdateStage.verifying;
      _progress = 1;
    });

    // The published digest is the only thing that proves the bytes arrived
    // intact, so a mismatch is deleted rather than handed to the installer.
    if (_asset.sha256.isNotEmpty) {
      final String digest = await UpdateDownloader.digestOf(target);
      if (digest.toLowerCase() != _asset.sha256) {
        try {
          await target.delete();
        } on FileSystemException {
          // Nothing else to do: the next attempt overwrites it.
        }
        _set(() {
          _stage = _UpdateStage.details;
          _problem = _UpdateProblem.corrupted;
          _file = null;
        });
        return;
      }
    }

    _set(() => _stage = _UpdateStage.installing);
    await _install(target);
  }

  Future<void> _install(File file) async {
    final UpdateService service = UpdateService.instance;
    bool allowed = await service.canInstallPackages();
    if (!allowed) allowed = await service.requestInstallPermission();
    if (!allowed) {
      _set(() {
        _stage = _UpdateStage.details;
        _problem = _UpdateProblem.installBlocked;
      });
      return;
    }

    OpenResult? result;
    try {
      result = await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );
    } on Object {
      result = null;
    }
    if (result == null || result.type != ResultType.done) {
      _set(() {
        _stage = _UpdateStage.details;
        _problem = _UpdateProblem.installer;
      });
      return;
    }

    // The installer copied what it needs; the cached package can go.
    _set(() => _stage = _UpdateStage.done);
    final Directory? directory = _directory;
    if (directory != null) {
      await UpdateDownloader.cleanUp(
        directory,
        keep: null,
        maxAge: Duration.zero,
      );
    }
    if (mounted) Navigator.of(context, rootNavigator: true).maybePop();
  }

  void _postpone() {
    UpdateService.instance.postpone(widget.check.manifest.version);
    Navigator.of(context, rootNavigator: true).maybePop();
  }

  String? _problemText(AppLocalizations l10n) => switch (_problem) {
    _UpdateProblem.none => null,
    _UpdateProblem.connection => l10n.updateNoConnection,
    _UpdateProblem.storage => l10n.updateLowStorage,
    _UpdateProblem.download => l10n.updateDownloadFailed,
    _UpdateProblem.corrupted => l10n.updateCorrupted,
    _UpdateProblem.installBlocked => l10n.updateInstallBlocked,
    _UpdateProblem.installer => l10n.updateInstallerFailed,
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final UpdateManifest manifest = widget.check.manifest;
    final AppNumbers numbers = appNumbersOf(context);
    final int size = _asset.size > 0 ? _asset.size : 0;
    final String? problem = _problemText(l10n);
    final bool busy =
        _stage == _UpdateStage.verifying || _stage == _UpdateStage.installing;

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Header(
            title: l10n.updateSheetTitle(manifest.version),
            subtitle: size > 0
                ? l10n.updateSizeLabel(
                    numbers.withUnit(size / (1024 * 1024), 'MB'),
                  )
                : null,
            onClose: widget.mandatory
                ? null
                : () => Navigator.of(context, rootNavigator: true).maybePop(),
          ),
          const SizedBox(height: AppSpacing.md),
          _Notes(
            notes: manifest.notesFor(
              Localizations.localeOf(context).languageCode,
            ),
          ),
          if (problem != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  PhosphorIconsRegular.warningCircle,
                  size: 16,
                  color: scheme.error,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    problem,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AnimatedSize(
            duration: AppDurations.normal,
            curve: AppCurves.standard,
            alignment: AlignmentDirectional.topCenter,
            child: AnimatedSwitcher(
              duration: AppDurations.fast,
              switchInCurve: AppCurves.standard,
              switchOutCurve: AppCurves.standard,
              transitionBuilder: (Widget child, Animation<double> animation) =>
                  FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      alignment: AlignmentDirectional.topStart,
                      child: child,
                    ),
                  ),
              child: KeyedSubtree(
                key: ValueKey<_UpdateStage>(_stage),
                child: _stage == _UpdateStage.downloading
                    ? _Progress(
                        progress: _progress,
                        received: _received,
                        total: _total,
                        onCancel: _downloader.cancel,
                        label: l10n.updateDownloadingLabel,
                      )
                    : busy
                    ? _Busy(
                        label: _stage == _UpdateStage.verifying
                            ? l10n.updateVerifyingLabel
                            : l10n.updateInstallingLabel,
                      )
                    : _stage == _UpdateStage.paused
                    ? _Actions(
                        message: l10n.updatePausedLabel,
                        secondaryLabel: l10n.updateCancelAction,
                        onSecondary: () => _set(() {
                          _stage = _UpdateStage.details;
                          _progress = 0;
                          _received = 0;
                        }),
                        primaryLabel: l10n.updateResumeAction,
                        onPrimary: () => _start(resume: true),
                      )
                    : _Actions(
                        message: null,
                        secondaryLabel: widget.mandatory
                            ? null
                            : l10n.updateLaterAction,
                        onSecondary: widget.mandatory ? null : _postpone,
                        primaryLabel: _problem == _UpdateProblem.none ||
                                _problem == _UpdateProblem.installBlocked
                            ? l10n.updateNowAction
                            : l10n.updateRetryAction,
                        onPrimary: () => _start(
                          resume:
                              _file != null &&
                              _problem != _UpdateProblem.corrupted,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
            PhosphorIconsRegular.arrowCircleDown,
            size: 26,
            color: scheme.primary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle != null) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (onClose != null)
          IconButton(
            onPressed: onClose,
            icon: const Icon(PhosphorIconsRegular.x, size: 20),
            style: IconButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// The additions and fixes, each as a short list. Scrolls when the release
/// notes are longer than the card.
class _Notes extends StatelessWidget {
  const _Notes({required this.notes});

  final UpdateNotes notes;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = AppLocalizations.of(context);

    final List<Widget> sections = <Widget>[
      if (notes.additions.isNotEmpty)
        _NoteSection(
          title: l10n.updateAdditionsTitle,
          lines: notes.additions,
          color: scheme.primary,
        ),
      if (notes.fixes.isNotEmpty)
        _NoteSection(
          title: l10n.updateFixesTitle,
          lines: notes.fixes,
          color: scheme.tertiary,
        ),
      if (notes.isEmpty)
        Text(
          l10n.changelogEmpty,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
    ];

    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int index = 0; index < sections.length; index++) ...<Widget>[
          if (index > 0) const SizedBox(height: AppSpacing.md),
          sections[index],
        ],
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 268),
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.xxs),
        child: body,
      ),
    );
  }
}

class _NoteSection extends StatelessWidget {
  const _NoteSection({
    required this.title,
    required this.lines,
    required this.color,
  });

  final String title;
  final List<String> lines;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 3,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                borderRadius: AppRadii.pillShape,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final String line in lines)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 7, end: 8),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    line,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.progress,
    required this.received,
    required this.total,
    required this.onCancel,
    required this.label,
  });

  final double progress;
  final int received;
  final int total;
  final VoidCallback onCancel;
  final String label;

  String _megabytes(BuildContext context, int bytes) => appNumbersOf(
    context,
  ).withUnit(bytes / (1024 * 1024), 'MB');

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String percent = appNumbersOf(context).percent(progress);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              percent,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _ProgressBar(value: progress),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: <Widget>[
            Text(
              total > 0
                  ? '${_megabytes(context, received)} / ${_megabytes(context, total)}'
                  : _megabytes(context, received),
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onSurfaceVariant,
                minimumSize: const Size(0, 40),
              ),
              child: Text(AppLocalizations.of(context).updateCancelAction),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: AppDurations.normal,
      curve: AppCurves.standard,
      builder: (BuildContext context, double animated, Widget? child) {
        return SizedBox(
          height: 8,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              return Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: AppRadii.pillShape,
                      ),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AnimatedContainer(
                      duration: AppDurations.fast,
                      curve: AppCurves.standard,
                      width: constraints.maxWidth * animated,
                      height: 8,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: <Color>[
                            scheme.primary,
                            Color.lerp(scheme.primary, scheme.tertiary, 0.45)!,
                          ],
                        ),
                        borderRadius: AppRadii.pillShape,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: scheme.primary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.message,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
  });

  final String? message;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final String primaryLabel;
  final VoidCallback onPrimary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (message != null) ...<Widget>[
          Text(
            message!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        Row(
          children: <Widget>[
            if (secondaryLabel != null)
              Expanded(
                child: TextButton(
                  onPressed: onSecondary,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                  child: Text(secondaryLabel!),
                ),
              ),
            if (secondaryLabel != null) const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: onPrimary,
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  minimumSize: const Size(0, 46),
                  shape: const StadiumBorder(),
                ),
                child: Text(primaryLabel),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
