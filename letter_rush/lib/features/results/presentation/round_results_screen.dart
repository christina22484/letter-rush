import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../game/application/game_controller.dart';
import '../../game/domain/game_models.dart';
import '../../lobby/application/room_controller.dart';

/// Round Results screen displaying all players' answers, per-field validity
/// indicators (icon + text, never color alone), round winner, and Next button.
class RoundResultsScreen extends ConsumerWidget {
  const RoundResultsScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final myUid = ref.watch(routeGuardProvider).state.uid;

    final roomAsync = ref.watch(roomStreamProvider(roomId));
    final playersAsync = ref.watch(playersStreamProvider(roomId));
    final gameAction = ref.watch(gameControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: roomAsync.maybeWhen(
          data: (room) => Text(
            l10n.resultsRoundTitle(room?.currentRound ?? 1),
          ),
          orElse: () => Text(l10n.resultsRoundTitle(1)),
        ),
        leading: IconButton(
          tooltip: l10n.commonLeave,
          onPressed: () =>
              ref.read(roomControllerProvider.notifier).leaveRoom(roomId),
          icon: const Icon(Icons.exit_to_app_rounded),
        ),
      ),
      body: ResponsiveBody(
        maxWidth: 840,
        child: roomAsync.when(
          loading: () => AppLoadingView(message: l10n.commonLoading),
          error: (_, __) => AppStatusStateView.error(context),
          data: (room) {
            if (room == null || room.currentRound <= 0) {
              return AppLoadingView(message: l10n.commonLoading);
            }

            final roundAsync = ref.watch(
              roundStreamProvider((
                roomId: room.id,
                roundNumber: room.currentRound,
              )),
            );
            final subsAsync = ref.watch(
              submissionsStreamProvider((
                roomId: room.id,
                roundNumber: room.currentRound,
              )),
            );

            final players = playersAsync.valueOrNull ?? const [];
            final namesByUid = {for (final p in players) p.uid: p.nickname};
            final isHost = room.hostUid == myUid;
            final isLastRound = room.currentRound >= room.totalRounds;

            return roundAsync.when(
              loading: () => AppLoadingView(message: l10n.commonLoading),
              error: (_, __) => AppStatusStateView.error(context),
              data: (round) {
                final winnerUid = round?.winnerUid;
                final winnerName =
                    winnerUid != null ? (namesByUid[winnerUid] ?? '') : null;

                return subsAsync.when(
                  loading: () => AppLoadingView(message: l10n.commonLoading),
                  error: (_, __) => AppStatusStateView.error(context),
                  data: (submissions) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          color: winnerName != null
                              ? colors.tertiaryContainer
                              : colors.surfaceContainerHigh,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.all(18),
                            child: Row(
                              children: [
                                Icon(
                                  winnerName != null
                                      ? Icons.emoji_events_rounded
                                      : Icons.balance_rounded,
                                  size: 32,
                                  color: winnerName != null
                                      ? colors.onTertiaryContainer
                                      : colors.onSurface,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    winnerName != null
                                        ? l10n.resultsWinnerBanner(winnerName)
                                        : l10n.resultsNoWinner,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: winnerName != null
                                          ? colors.onTertiaryContainer
                                          : colors.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Expanded(
                          child: submissions.isEmpty
                              ? AppStatusStateView.empty(
                                  context,
                                  message: l10n.resultsNoWinner,
                                )
                              : ListView.separated(
                                  itemCount: submissions.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (ctx, index) {
                                    final sub = submissions[index];
                                    final name =
                                        namesByUid[sub.uid] ?? 'Player';
                                    return Card(
                                      child: Padding(
                                        padding:
                                            const EdgeInsetsDirectional.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    name,
                                                    style: theme
                                                        .textTheme.titleMedium,
                                                  ),
                                                ),
                                                if (sub.isWinner)
                                                  Chip(
                                                    avatar: const Icon(
                                                      Icons.star_rounded,
                                                      size: 16,
                                                    ),
                                                    label: Text(
                                                      l10n.lobbyHostBadge ==
                                                              'Host'
                                                          ? '+1'
                                                          : '+١',
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            _ResultRow(
                                              label: l10n.gameCategoryCountry,
                                              value: sub.country,
                                              status: sub.statusFor(
                                                CategoryKey.country,
                                              ),
                                            ),
                                            _ResultRow(
                                              label: l10n.gameCategoryAnimal,
                                              value: sub.animal,
                                              status: sub.statusFor(
                                                CategoryKey.animal,
                                              ),
                                            ),
                                            _ResultRow(
                                              label: l10n.gameCategoryName,
                                              value: sub.name,
                                              status: sub.statusFor(
                                                CategoryKey.name,
                                              ),
                                            ),
                                            _ResultRow(
                                              label: l10n.gameCategoryObject,
                                              value: sub.object,
                                              status: sub.statusFor(
                                                CategoryKey.object,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                        const SizedBox(height: 14),
                        if (isHost)
                          FilledButton.icon(
                            onPressed: gameAction.isSubmitting
                                ? null
                                : () => ref
                                    .read(gameControllerProvider.notifier)
                                    .advanceRound(room.id),
                            icon: Icon(
                              isLastRound
                                  ? Icons.leaderboard_rounded
                                  : Icons.navigate_next_rounded,
                            ),
                            label: Text(
                              isLastRound
                                  ? l10n.resultsViewFinal
                                  : l10n.resultsNextRound,
                            ),
                          )
                        else
                          Card(
                            child: Padding(
                              padding: const EdgeInsetsDirectional.all(14),
                              child: Text(
                                l10n.resultsWaitingHost,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.label,
    required this.value,
    required this.status,
  });

  final String label;
  final String value;
  final FieldValidationStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isValid = status == FieldValidationStatus.valid;
    final statusLabel = switch (status) {
      FieldValidationStatus.valid => l10n.votingAutoApproved,
      FieldValidationStatus.invalidAuto => l10n.votingAutoRejected,
      FieldValidationStatus.rejectedByVote => l10n.votingRejected,
    };

    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            isValid ? Icons.check_circle_outline_rounded : Icons.cancel_outlined,
            size: 18,
            color: isValid ? colors.tertiary : colors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$label: ${value.isEmpty ? '—' : value}',
              style: theme.textTheme.bodyMedium?.copyWith(
                decoration: isValid ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
          Text(
            statusLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: isValid ? colors.tertiary : colors.error,
            ),
          ),
        ],
      ),
    );
  }
}
