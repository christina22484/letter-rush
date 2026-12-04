import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/config/app_logger.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../settings/presentation/report_player_dialog.dart';
import '../application/room_controller.dart';
import '../domain/room_models.dart';

/// Multiplayer Lobby showing 6-char room code, QR modal, 2–5 players,
/// host kick/block controls, player reporting, and Start Game button.
class LobbyScreen extends ConsumerWidget {
  const LobbyScreen({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roomAsync = ref.watch(roomStreamProvider(roomId));
    final playersAsync = ref.watch(playersStreamProvider(roomId));
    final actionState = ref.watch(roomControllerProvider);
    final myUid = ref.watch(routeGuardProvider).state.uid;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.lobbyTitle),
        leading: IconButton(
          tooltip: l10n.commonLeave,
          onPressed: () =>
              ref.read(roomControllerProvider.notifier).leaveRoom(roomId),
          icon: const Icon(Icons.exit_to_app_rounded),
        ),
      ),
      body: ResponsiveBody(
        child: roomAsync.when(
          loading: () => AppLoadingView(message: l10n.commonLoading),
          error: (error, stack) {
            AppLogger.error('LobbyRoomStream', error, stack);
            return AppStatusStateView.error(
              context,
              message: AppFailure.fromException(error).localizedMessage(l10n),
              onRetry: () =>
                  ref.read(roomControllerProvider.notifier).leaveRoom(roomId),
            );
          },
          data: (room) {
            if (room == null) {
              return AppStatusStateView.error(
                context,
                message: l10n.joinRoomNotFound,
                onRetry: () =>
                    ref.read(roomControllerProvider.notifier).leaveRoom(roomId),
              );
            }

            return playersAsync.when(
              loading: () => AppLoadingView(message: l10n.commonLoading),
              error: (error, stack) {
                AppLogger.error('LobbyPlayersStream', error, stack);
                return AppStatusStateView.error(
                  context,
                  message: AppFailure.fromException(error).localizedMessage(l10n),
                  onRetry: () =>
                      ref.read(roomControllerProvider.notifier).leaveRoom(roomId),
                );
              },
              data: (players) {
                final activePlayers =
                    players.where((p) => p.isActive).toList(growable: false);
                final isHost = room.hostUid == myUid;
                final canStart =
                    isHost && activePlayers.length >= AppConstants.minPlayers;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      color: colors.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.all(18),
                        child: Column(
                          children: [
                            Text(
                              l10n.lobbyRoomCodeLabel,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              room.code,
                              style: theme.textTheme.displaySmall?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 6,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: room.code),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(l10n.lobbyCodeCopied),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.copy_rounded),
                                  label: Text(l10n.lobbyCopyCode),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () =>
                                      _showQrDialog(context, room.code, l10n),
                                  icon: const Icon(Icons.qr_code_2_rounded),
                                  label: Text(l10n.lobbyShareQr),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.lobbyPlayersCount(
                        activePlayers.length,
                        AppConstants.maxPlayers,
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: activePlayers.isEmpty
                          ? AppStatusStateView.empty(
                              context,
                              message: l10n.lobbyNeedMorePlayers,
                            )
                          : ListView.separated(
                              itemCount: activePlayers.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, index) {
                                final p = activePlayers[index];
                                final isMe = p.uid == myUid;
                                return Card(
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      child: Text(
                                        p.nickname.characters.first
                                            .toUpperCase(),
                                      ),
                                    ),
                                    title: Text(p.nickname),
                                    subtitle: Wrap(
                                      spacing: 6,
                                      children: [
                                        if (p.isHost)
                                          Chip(
                                            label: Text(l10n.lobbyHostBadge),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                        if (isMe)
                                          Chip(
                                            label: Text(l10n.lobbyYouBadge),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                        if (p.connectionState ==
                                            PlayerConnectionState.disconnected)
                                          Chip(
                                            label: Text(
                                                l10n.lobbyDisconnectedBadge),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                      ],
                                    ),
                                    trailing: isMe
                                        ? null
                                        : PopupMenuButton<String>(
                                            onSelected: (action) async {
                                              if (action == 'report') {
                                                await showReportPlayerDialog(
                                                  context: context,
                                                  ref: ref,
                                                  roomId: roomId,
                                                  roundNumber: 0,
                                                  reportedUid: p.uid,
                                                  playerName: p.nickname,
                                                  excerpt: p.nickname,
                                                );
                                              } else if (action == 'kick') {
                                                await _confirmKick(
                                                  context,
                                                  ref,
                                                  roomId,
                                                  p,
                                                  l10n,
                                                );
                                              }
                                            },
                                            itemBuilder: (_) => [
                                              PopupMenuItem(
                                                value: 'report',
                                                child: Text(
                                                    l10n.lobbyReportPlayer),
                                              ),
                                              if (isHost)
                                                PopupMenuItem(
                                                  value: 'kick',
                                                  child: Text(
                                                      l10n.lobbyKickPlayer),
                                                ),
                                            ],
                                          ),
                                  ),
                                );
                              },
                            ),
                    ),
                    if (actionState.failure != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        actionState.failure!.localizedMessage(l10n),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (activePlayers.length < AppConstants.minPlayers)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 8),
                        child: Text(
                          l10n.lobbyNeedMorePlayers,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (isHost)
                      FilledButton.icon(
                        onPressed: canStart && !actionState.isBusy
                            ? () => ref
                                .read(roomControllerProvider.notifier)
                                .startGame(roomId)
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(l10n.lobbyStartGame),
                      )
                    else
                      Card(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.all(14),
                          child: Text(
                            l10n.lobbyWaitingForHost,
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
        ),
      ),
    );
  }

  Future<void> _showQrDialog(
    BuildContext context,
    String code,
    AppLocalizations l10n,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.lobbyShareQr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: code,
                size: 200,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              code,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    letterSpacing: 4,
                  ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.commonClose),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmKick(
    BuildContext context,
    WidgetRef ref,
    String roomId,
    RoomPlayer target,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.lobbyKickPlayer),
        content: Text(l10n.lobbyKickConfirm(target.nickname)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(roomControllerProvider.notifier)
          .kickPlayer(roomId, target.uid);
    }
  }
}
