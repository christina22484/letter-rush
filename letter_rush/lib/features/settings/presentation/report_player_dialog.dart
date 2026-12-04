import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../data/firebase_moderation_repository.dart';

/// Displays an accessible dialog allowing players to report another player's
/// nickname or round answers for moderation review.
Future<void> showReportPlayerDialog({
  required BuildContext context,
  required WidgetRef ref,
  required String roomId,
  required int roundNumber,
  required String reportedUid,
  required String playerName,
  required String excerpt,
}) async {
  final l10n = AppLocalizations.of(context);
  final reasonController = TextEditingController();

  final submitted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.reportDialogTitle(playerName)),
      content: TextField(
        controller: reasonController,
        maxLength: 300,
        maxLines: 3,
        decoration: InputDecoration(
          hintText: l10n.reportReasonHint,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () async {
            final reason = reasonController.text.trim();
            if (reason.length < 3) {
              return;
            }
            await ref.read(moderationRepositoryProvider).reportPlayer(
                  reportedUid: reportedUid,
                  roomId: roomId,
                  roundNumber: roundNumber,
                  reason: reason,
                  contentExcerpt: excerpt,
                );
            if (ctx.mounted) {
              Navigator.of(ctx).pop(true);
            }
          },
          child: Text(l10n.commonConfirm),
        ),
      ],
    ),
  );

  reasonController.dispose();

  if (submitted == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.reportSubmitted)),
    );
  }
}
