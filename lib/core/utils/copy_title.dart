import 'package:anilord/core/l10n/generated/app_localizations.dart';
import 'package:anilord/core/widgets/app_toast.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Puts an anime's own name on the clipboard, for sharing it by hand.
Future<void> copyAnimeTitle(BuildContext context, String title) async {
  final String value = title.trim();
  if (value.isEmpty) return;
  final AppLocalizations l10n = AppLocalizations.of(context);
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  AppToast.success(context, l10n.titleCopied);
}
