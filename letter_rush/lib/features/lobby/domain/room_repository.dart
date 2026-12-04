import 'room_models.dart';

/// Repository abstraction for room lifecycle, lobby presence, and host controls.
abstract class RoomRepository {
  Future<({String roomId, String code})> createRoom({
    required String nickname,
    required GameLanguage gameLanguage,
    required int totalRounds,
    required bool includeHardLetters,
  });

  Future<String> joinRoom({
    required String code,
    required String nickname,
  });

  Stream<GameRoom?> watchRoom(String roomId);
  Stream<List<RoomPlayer>> watchPlayers(String roomId);

  Future<int> sendHeartbeat(String roomId);
  Future<void> leaveRoom(String roomId);
  Future<void> kickPlayer({
    required String roomId,
    required String targetUid,
  });

  Future<void> startGame(String roomId);
  Future<void> playAgain(String roomId);
}
