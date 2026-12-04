import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../lobby/application/room_controller.dart';
import '../../lobby/domain/room_models.dart';

/// Final Standings screen displaying the round-wins leaderboard, champion/tie,
/// insufficient-players banner if ended early, and Play Again / Leave actions.
class FinalResultsScreen extends ConsumerWidget {
  const FinalResultsScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final myUid = ref.watch(routeGuardProvider).state.uid;

    final roomAsync = ref.watch(roomStreamProvider(roomId));
    final playersAsync = ref.watch(playersStreamProvider(roomId));
    final roomAction = ref.watch(roomControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.finalTitle),
        automaticallyImplyLeading: false,
      ),
      body: ResponsiveBody(
        child: roomAsync.when(
          loading: () => AppLoadingView(message: l10n.commonLoading),
          error: (_, __) => AppStatusStateView.error(context),
          data: (room) {
            if (room == null) {
              return AppStatusStateView.error(context);
            }
            return playersAsync.when(
              loading: () => AppLoadingView(message: l10n.commonLoading),
              error: (_, __) => AppStatusStateView.error(context),
              data: (players) {
                final ranked = players.where((p) => p.isActive).toList()
                  ..sort((a, b) => b.score.compareTo(a.score));

                final topScore = ranked.isNotEmpty ? ranked.first.score : 0;
                final topPlayers = ranked
                    .where((p) => p.score == topScore && topScore > 0)
                    .toList();

                final headline = switch (topPlayers.length) {
                  0 => l10n.finalTie,
                  1 => l10n.finalChampion(topPlayers.first.nickname),
                  _ => l10n.finalTie,
                };

                final isHost = room.hostUid == myUid;
                final endedEarly =
                    room.endReason == RoomEndReason.insufficientPlayers;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (endedEarly) ...[
                      Card(
                        color: colors.secondaryContainer,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.all(14),
                          child: Text(
                            l10n.finalEndedInsufficientPlayers,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Card(
                      color: colors.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.emoji_events_rounded,
                              size: 48,
                              color: colors.onPrimaryContainer,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              headline,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.w800,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: ListView.separated(
                        itemCount: ranked.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, index) {
                          final p = ranked[index];
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                child: Text('${index + 1}'),
                              ),
                              title: Text(p.nickname),
                              trailing: Text(
                                l10n.finalScorePoints(p.score),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (isHost && !endedEarly) ...[
                      FilledButton.icon(
                        onPressed: roomAction.isBusy
                            ? null
                            : () => ref
                                .read(roomControllerProvider.notifier)
                                .playAgain(room.id),
                        icon: const Icon(Icons.replay_rounded),
                        label: Text(l10n.finalPlayAgain),
                      ),
                      const SizedBox(height: 10),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => ref
                          .read(roomControllerProvider.notifier)
                          .leaveRoom(room.id),
                      icon: const Icon(Icons.exit_to_app_rounded),
                      label: Text(l10n.finalLeaveRoom),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
