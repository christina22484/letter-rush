import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_routes.dart';
import '../domain/room_models.dart';
import '../domain/room_repository.dart';

class FirebaseRoomRepository implements RoomRepository {
  FirebaseRoomRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'europe-west1');

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  @override
  Future<({String roomId, String code})> createRoom({
    required String nickname,
    required GameLanguage gameLanguage,
    required int totalRounds,
    required bool includeHardLetters,
  }) async {
    final callable = _functions.httpsCallable('createRoom');
    final result = await callable.call<Map<String, dynamic>>({
      'nickname': nickname,
      'gameLanguage': gameLanguage.name,
      'totalRounds': totalRounds,
      'includeHardLetters': includeHardLetters,
    });
    final data = result.data;
    return (
      roomId: data['roomId'] as String,
      code: data['code'] as String,
    );
  }

  @override
  Future<String> joinRoom({
    required String code,
    required String nickname,
  }) async {
    final callable = _functions.httpsCallable('joinRoom');
    final result = await callable.call<Map<String, dynamic>>({
      'code': code.trim().toUpperCase(),
      'nickname': nickname,
    });
    return result.data['roomId'] as String;
  }

  @override
  Stream<GameRoom?> watchRoom(String roomId) {
    return _firestore.collection('rooms').doc(roomId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) {
        return null;
      }
      final d = snap.data()!;
      return GameRoom(
        id: snap.id,
        code: (d['code'] as String?) ?? '',
        hostUid: (d['hostUid'] as String?) ?? '',
        phase: _parsePhase(d['status'] as String?),
        gameLanguage: (d['gameLanguage'] as String?) == 'ar'
            ? GameLanguage.ar
            : GameLanguage.en,
        totalRounds: (d['totalRounds'] as num?)?.toInt() ?? 5,
        includeHardLetters: (d['includeHardLetters'] as bool?) ?? false,
        currentRound: (d['currentRound'] as num?)?.toInt() ?? 0,
        playerCount: (d['playerCount'] as num?)?.toInt() ?? 0,
        blockedUids:
            (d['blockedUids'] as List<dynamic>?)?.cast<String>() ?? const [],
        endReason: _parseEndReason(d['endReason'] as String?),
      );
    });
  }

  @override
  Stream<List<RoomPlayer>> watchPlayers(String roomId) {
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('players')
        .orderBy('joinedAt')
        .snapshots()
        .map((snap) {
      return snap.docs.map((doc) {
        final d = doc.data();
        final joinedTs = d['joinedAt'] as Timestamp?;
        return RoomPlayer(
          uid: doc.id,
          nickname: (d['nickname'] as String?) ?? '',
          isHost: (d['isHost'] as bool?) ?? false,
          connectionState: _parseConnectionState(d['connectionState'] as String?),
          score: (d['score'] as num?)?.toInt() ?? 0,
          joinedAt: joinedTs?.toDate() ?? DateTime.now(),
        );
      }).toList();
    });
  }

  @override
  Future<int> sendHeartbeat(String roomId) async {
    final callable = _functions.httpsCallable('heartbeat');
    final res = await callable.call<Map<String, dynamic>>({'roomId': roomId});
    return (res.data['serverNowMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
  }

  @override
  Future<void> leaveRoom(String roomId) async {
    await _functions.httpsCallable('leaveRoom').call<Map<String, dynamic>>({
      'roomId': roomId,
    });
  }

  @override
  Future<void> kickPlayer({
    required String roomId,
    required String targetUid,
  }) async {
    await _functions.httpsCallable('kickPlayer').call<Map<String, dynamic>>({
      'roomId': roomId,
      'targetUid': targetUid,
    });
  }

  @override
  Future<void> startGame(String roomId) async {
    await _functions.httpsCallable('startGame').call<Map<String, dynamic>>({
      'roomId': roomId,
    });
  }

  @override
  Future<void> playAgain(String roomId) async {
    await _functions.httpsCallable('playAgain').call<Map<String, dynamic>>({
      'roomId': roomId,
    });
  }

  RoomPhase _parsePhase(String? raw) {
    return switch (raw) {
      'countdown' => RoomPhase.countdown,
      'playing' => RoomPhase.playing,
      'locked' => RoomPhase.locked,
      'voting' => RoomPhase.voting,
      'results' => RoomPhase.results,
      'finished' => RoomPhase.finished,
      _ => RoomPhase.lobby,
    };
  }

  PlayerConnectionState _parseConnectionState(String? raw) {
    return switch (raw) {
      'disconnected' => PlayerConnectionState.disconnected,
      'removed' => PlayerConnectionState.removed,
      _ => PlayerConnectionState.connected,
    };
  }

  RoomEndReason? _parseEndReason(String? raw) {
    return switch (raw) {
      'completed' => RoomEndReason.completed,
      'insufficient_players' => RoomEndReason.insufficientPlayers,
      'expired' => RoomEndReason.expired,
      _ => null,
    };
  }
}

final roomRepositoryProvider = Provider<RoomRepository>((ref) {
  return FirebaseRoomRepository();
});
