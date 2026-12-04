import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../game/application/game_controller.dart';
import '../../game/domain/game_models.dart';
import '../../lobby/application/room_controller.dart';
import '../../settings/presentation/report_player_dialog.dart';

/// 10-second peer review screen where players can tap Reject on questionable
/// Animal, Name, or Object answers from other players.
class VotingScreen extends ConsumerStatefulWidget {
  const VotingScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<VotingScreen> createState() => _VotingScreenState();
}

class _VotingScreenState extends ConsumerState<VotingScreen> {
  final Map<String, Set<VotableCategory>> _localRejections = {};
  Timer? _countdownTimer;
  int _secondsLeft = 10;
  bool _triggeredFinalize = false;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(
      const Duration(milliseconds: 300),
      (_) => _tickTimer(),
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _tickTimer() {
    final room = ref.read(roomStreamProvider(widget.roomId)).valueOrNull;
    if (room == null || room.currentRound <= 0) {
      return;
    }
    final round = ref
        .read(
          roundStreamProvider((
            roomId: widget.roomId,
            roundNumber: room.currentRound,
          )),
        )
        .valueOrNull;
    final votingEnd = round?.votingEndAt;
    if (votingEnd == null) {
      return;
    }

    final offsetMs = ref.read(serverClockOffsetMsProvider);
    final serverNowMs = DateTime.now().millisecondsSinceEpoch + offsetMs;
    final diffMs = votingEnd.millisecondsSinceEpoch - serverNowMs;
    final secs = diffMs <= 0 ? 0 : ((diffMs + 999) ~/ 1000).clamp(0, 12);

    if (secs != _secondsLeft && mounted) {
      setState(() => _secondsLeft = secs);
    }

    if (diffMs <= 0 && !_triggeredFinalize) {
      _triggeredFinalize = true;
      unawaited(
        ref.read(gameControllerProvider.notifier).finalizeVoting(
              roomId: widget.roomId,
              roundNumber: room.currentRound,
            ),
      );
    }
  }

  Future<void> _toggleReject(
    int roundNumber,
    String targetUid,
    VotableCategory category,
  ) async {
    setState(() {
      final set = _localRejections.putIfAbsent(
        targetUid,
        () => <VotableCategory>{},
      );
      if (set.contains(category)) {
        set.remove(category);
      } else {
        set.add(category);
      }
    });
    await ref.read(gameControllerProvider.notifier).castVote(
          roomId: widget.roomId,
          roundNumber: roundNumber,
          rejections: _localRejections,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final myUid = ref.watch(routeGuardProvider).state.uid;

    final roomAsync = ref.watch(roomStreamProvider(widget.roomId));
    final playersAsync = ref.watch(playersStreamProvider(widget.roomId));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.votingTitle),
        automaticallyImplyLeading: false,
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16),
            child: Chip(
              avatar: const Icon(Icons.timer_outlined, size: 18),
              label: Text(l10n.votingSecondsLeft(_secondsLeft)),
            ),
          ),
        ],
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
            final subsAsync = ref.watch(
              submissionsStreamProvider((
                roomId: room.id,
                roundNumber: room.currentRound,
              )),
            );
            final players = playersAsync.valueOrNull ?? const [];
            final namesByUid = {for (final p in players) p.uid: p.nickname};

            return subsAsync.when(
              loading: () => AppLoadingView(message: l10n.commonLoading),
              error: (_, __) => AppStatusStateView.error(context),
              data: (submissions) {
                final others = submissions
                    .where((s) => s.uid != myUid)
                    .toList(growable: false);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.votingSubtitle,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: others.isEmpty
                          ? AppStatusStateView.empty(
                              context,
                              message: l10n.votingEmptyState,
                            )
                          : ListView.separated(
                              itemCount: others.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (ctx, index) {
                                final sub = others[index];
                                final playerName =
                                    namesByUid[sub.uid] ?? 'Player';
                                final rejectedSet = _localRejections[sub.uid] ??
                                    const <VotableCategory>{};

                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsetsDirectional.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                playerName,
                                                style:
                                                    theme.textTheme.titleMedium,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: l10n.lobbyReportPlayer,
                                              onPressed: () =>
                                                  showReportPlayerDialog(
                                                context: context,
                                                ref: ref,
                                                roomId: room.id,
                                                roundNumber: room.currentRound,
                                                reportedUid: sub.uid,
                                                playerName: playerName,
                                                excerpt:
                                                    '${sub.animal} / ${sub.name} / ${sub.object}',
                                              ),
                                              icon: const Icon(
                                                Icons.flag_outlined,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        _VotableAnswerRow(
                                          categoryLabel: l10n.gameCategoryAnimal,
                                          answer: sub.animal,
                                          autoStatus: sub.statusFor(
                                            CategoryKey.animal,
                                          ),
                                          isRejectedByMe: rejectedSet.contains(
                                            VotableCategory.animal,
                                          ),
                                          onToggleReject: () => _toggleReject(
                                            room.currentRound,
                                            sub.uid,
                                            VotableCategory.animal,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        _VotableAnswerRow(
                                          categoryLabel: l10n.gameCategoryName,
                                          answer: sub.name,
                                          autoStatus: sub.statusFor(
                                            CategoryKey.name,
                                          ),
                                          isRejectedByMe: rejectedSet.contains(
                                            VotableCategory.name,
                                          ),
                                          onToggleReject: () => _toggleReject(
                                            room.currentRound,
                                            sub.uid,
                                            VotableCategory.name,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        _VotableAnswerRow(
                                          categoryLabel: l10n.gameCategoryObject,
                                          answer: sub.object,
                                          autoStatus: sub.statusFor(
                                            CategoryKey.object,
                                          ),
                                          isRejectedByMe: rejectedSet.contains(
                                            VotableCategory.object,
                                          ),
                                          onToggleReject: () => _toggleReject(
                                            room.currentRound,
                                            sub.uid,
                                            VotableCategory.object,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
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

class _VotableAnswerRow extends StatelessWidget {
  const _VotableAnswerRow({
    required this.categoryLabel,
    required this.answer,
    required this.autoStatus,
    required this.isRejectedByMe,
    required this.onToggleReject,
  });

  final String categoryLabel;
  final String answer;
  final FieldValidationStatus autoStatus;
  final bool isRejectedByMe;
  final VoidCallback onToggleReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canVote = autoStatus == FieldValidationStatus.valid;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                categoryLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(
                answer.isEmpty ? '—' : answer,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (!canVote)
          Chip(
            avatar: Icon(Icons.block_rounded, size: 16, color: colors.error),
            label: Text(l10n.votingAutoRejected),
          )
        else
          FilterChip(
            selected: isRejectedByMe,
            selectedColor: colors.errorContainer,
            checkmarkColor: colors.onErrorContainer,
            avatar: isRejectedByMe
                ? null
                : const Icon(Icons.thumb_down_alt_outlined, size: 18),
            label: Text(
              isRejectedByMe ? l10n.votingRejected : l10n.votingReject,
            ),
            onSelected: (_) => onToggleReject(),
          ),
      ],
    );
  }
}
