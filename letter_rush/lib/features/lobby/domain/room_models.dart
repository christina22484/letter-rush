import 'package:equatable/equatable.dart';

import '../../../core/router/app_routes.dart';

enum GameLanguage { en, ar }

enum PlayerConnectionState { connected, disconnected, removed }

enum RoomEndReason { completed, insufficientPlayers, expired }

/// Player record inside `rooms/{roomId}/players/{uid}`.
class RoomPlayer extends Equatable {
  const RoomPlayer({
    required this.uid,
    required this.nickname,
    required this.isHost,
    required this.connectionState,
    required this.score,
    required this.joinedAt,
  });

  final String uid;
  final String nickname;
  final bool isHost;
  final PlayerConnectionState connectionState;
  final int score;
  final DateTime joinedAt;

  bool get isActive => connectionState != PlayerConnectionState.removed;

  @override
  List<Object?> get props => [
        uid,
        nickname,
        isHost,
        connectionState,
        score,
        joinedAt,
      ];
}

/// Room document `rooms/{roomId}`.
class GameRoom extends Equatable {
  const GameRoom({
    required this.id,
    required this.code,
    required this.hostUid,
    required this.phase,
    required this.gameLanguage,
    required this.totalRounds,
    required this.includeHardLetters,
    required this.currentRound,
    required this.playerCount,
    required this.blockedUids,
    this.endReason,
  });

  final String id;
  final String code;
  final String hostUid;
  final RoomPhase phase;
  final GameLanguage gameLanguage;
  final int totalRounds;
  final bool includeHardLetters;
  final int currentRound;
  final int playerCount;
  final List<String> blockedUids;
  final RoomEndReason? endReason;

  @override
  List<Object?> get props => [
        id,
        code,
        hostUid,
        phase,
        gameLanguage,
        totalRounds,
        includeHardLetters,
        currentRound,
        playerCount,
        blockedUids,
        endReason,
      ];
}
