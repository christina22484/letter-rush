import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/letter_pool.dart';
import '../../../core/utils/profanity_filter.dart';
import '../../../core/utils/text_normalizer.dart';
import '../domain/room_models.dart';
import '../domain/room_repository.dart';

class _CodeCollisionException implements Exception {
  const _CodeCollisionException();
}

class FirebaseRoomRepository implements RoomRepository {
  FirebaseRoomRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId:
                  'ai-studio-android-letterru-a94035bd-2309-4256-ba9c-5ec9a8b2ea6c',
            ),
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final Random _random = Random.secure();

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Authentication required.');
    }
    return uid;
  }

  String _generateRoomCode() {
    final buffer = StringBuffer();
    for (int i = 0; i < AppConstants.roomCodeLength; i++) {
      buffer.write(_codeAlphabet[_random.nextInt(_codeAlphabet.length)]);
    }
    return buffer.toString();
  }

  Timestamp _roomExpiryTimestamp() {
    return Timestamp.fromDate(
      DateTime.now().add(const Duration(hours: AppConstants.roomExpirationHours)),
    );
  }

  @override
  Future<({String roomId, String code})> createRoom({
    required String nickname,
    required GameLanguage gameLanguage,
    required int totalRounds,
    required bool includeHardLetters,
  }) async {
    final uid = _requireUid();
    final cleanNickname = TextNormalizer.sanitize(nickname);
    if (cleanNickname.length < AppConstants.minNicknameLength ||
        cleanNickname.length > AppConstants.maxNicknameLength ||
        !TextNormalizer.isValidNicknameFormat(cleanNickname) ||
        ProfanityFilter.containsProfanity(cleanNickname)) {
      throw const ValidationFailure('Nickname is not allowed.');
    }

    final safeRounds = totalRounds.clamp(
      AppConstants.minRounds,
      AppConstants.maxRounds,
    );

    final roomRef = _firestore.collection('rooms').doc();
    for (int attempt = 0; attempt < 5; attempt++) {
      final candidate = _generateRoomCode();
      final codeRef = _firestore.collection('roomCodes').doc(candidate);

      try {
        await _firestore.runTransaction((tx) async {
          final existing = await tx.get(codeRef);
          if (existing.exists) {
            final exp = existing.data()?['expiresAt'] as Timestamp?;
            if (exp != null && exp.toDate().isAfter(DateTime.now())) {
              throw const _CodeCollisionException();
            }
          }

          final expiresAt = _roomExpiryTimestamp();

          tx.set(codeRef, {
            'code': candidate,
            'roomId': roomRef.id,
            'hostUid': uid,
            'expiresAt': expiresAt,
            'createdAt': FieldValue.serverTimestamp(),
          });

          tx.set(roomRef, {
            'code': candidate,
            'hostUid': uid,
            'status': 'lobby',
            'gameLanguage': gameLanguage.name,
            'totalRounds': safeRounds,
            'includeHardLetters': includeHardLetters,
            'currentRound': 0,
            'usedLetters': <String>[],
            'playerCount': 1,
            'memberUids': <String>[uid],
            'blockedUids': <String>[],
            'endReason': null,
            'createdAt': FieldValue.serverTimestamp(),
            'lastActivityAt': FieldValue.serverTimestamp(),
            'expiresAt': expiresAt,
          });

          tx.set(roomRef.collection('players').doc(uid), {
            'uid': uid,
            'nickname': cleanNickname,
            'isHost': true,
            'connectionState': 'connected',
            'lastSeenAt': FieldValue.serverTimestamp(),
            'disconnectedAt': null,
            'score': 0,
            'joinedAt': FieldValue.serverTimestamp(),
          });
        });

        return (roomId: roomRef.id, code: candidate);
      } on _CodeCollisionException {
        continue;
      }
    }

    throw const GenericFailure();
  }

  @override
  Future<String> joinRoom({
    required String code,
    required String nickname,
  }) async {
    final uid = _requireUid();
    final cleanNickname = TextNormalizer.sanitize(nickname);
    if (cleanNickname.length < AppConstants.minNicknameLength ||
        cleanNickname.length > AppConstants.maxNicknameLength ||
        !TextNormalizer.isValidNicknameFormat(cleanNickname) ||
        ProfanityFilter.containsProfanity(cleanNickname)) {
      throw const ValidationFailure('Nickname is not allowed.');
    }

    final cleanCode = code.trim().toUpperCase();
    final codeSnap =
        await _firestore.collection('roomCodes').doc(cleanCode).get();
    if (!codeSnap.exists || codeSnap.data() == null) {
      throw const RoomNotFoundFailure();
    }
    final roomId = codeSnap.data()!['roomId'] as String?;
    if (roomId == null || roomId.isEmpty) {
      throw const RoomNotFoundFailure();
    }

    final roomRef = _firestore.collection('rooms').doc(roomId);
    final playerRef = roomRef.collection('players').doc(uid);

    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      final playerSnap = await tx.get(playerRef);

      if (!roomSnap.exists || roomSnap.data() == null) {
        throw const RoomNotFoundFailure();
      }

      final room = roomSnap.data()!;
      final expiresAt = room['expiresAt'] as Timestamp?;
      if ((expiresAt != null && !expiresAt.toDate().isAfter(DateTime.now())) ||
          room['status'] == 'finished') {
        throw const RoomNotFoundFailure();
      }

      final blockedUids =
          (room['blockedUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      if (blockedUids.contains(uid)) {
        throw const BlockedFromRoomFailure();
      }

      final nextExpiry = _roomExpiryTimestamp();
      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();

      if (playerSnap.exists &&
          playerSnap.data()?['connectionState'] != 'removed' &&
          memberUids.contains(uid)) {
        tx.update(playerRef, {
          'nickname': cleanNickname,
          'connectionState': 'connected',
          'lastSeenAt': FieldValue.serverTimestamp(),
          'disconnectedAt': null,
        });
        tx.update(roomRef, {
          'lastActivityAt': FieldValue.serverTimestamp(),
          'expiresAt': nextExpiry,
        });
        return;
      }

      if (room['status'] != 'lobby') {
        throw const GameInProgressFailure();
      }

      final currentCount = (room['playerCount'] as num?)?.toInt() ?? 0;
      if (currentCount >= AppConstants.maxPlayers ||
          memberUids.length >= AppConstants.maxPlayers) {
        throw const RoomFullFailure();
      }

      final nextMembers = <String>[...memberUids, uid];

      tx.set(playerRef, {
        'uid': uid,
        'nickname': cleanNickname,
        'isHost': false,
        'connectionState': 'connected',
        'lastSeenAt': FieldValue.serverTimestamp(),
        'disconnectedAt': null,
        'score': 0,
        'joinedAt': FieldValue.serverTimestamp(),
      });

      tx.update(roomRef, {
        'memberUids': nextMembers,
        'playerCount': nextMembers.length,
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': nextExpiry,
      });
    });

    return roomId;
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
    final uid = _requireUid();
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('players')
        .doc(uid)
        .update({
      'connectionState': 'connected',
      'lastSeenAt': FieldValue.serverTimestamp(),
      'disconnectedAt': null,
    });
    return DateTime.now().millisecondsSinceEpoch;
  }

  @override
  Future<void> leaveRoom(String roomId) async {
    final uid = _requireUid();
    await _removePlayerFromRoom(roomId, uid, blockPlayer: false);
  }

  @override
  Future<void> kickPlayer({
    required String roomId,
    required String targetUid,
  }) async {
    final uid = _requireUid();
    if (uid == targetUid) {
      throw const ValidationFailure('Host cannot kick themselves.');
    }
    await _removePlayerFromRoom(
      roomId,
      targetUid,
      blockPlayer: true,
      requiredHostUid: uid,
    );
  }

  Future<void> _removePlayerFromRoom(
    String roomId,
    String targetUid, {
    required bool blockPlayer,
    String? requiredHostUid,
  }) async {
    final roomRef = _firestore.collection('rooms').doc(roomId);

    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists || roomSnap.data() == null) {
        return;
      }

      final room = roomSnap.data()!;
      if (requiredHostUid != null && room['hostUid'] != requiredHostUid) {
        throw const GenericFailure();
      }

      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      final playerSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roomRef.collection('players').doc(m))),
      );

      final code = room['code'] as String?;
      final codeRef = (code != null && code.isNotEmpty)
          ? _firestore.collection('roomCodes').doc(code)
          : null;
      final codeSnap = codeRef != null ? await tx.get(codeRef) : null;

      DocumentSnapshot<Map<String, dynamic>>? targetDoc;
      for (final snap in playerSnaps) {
        if (snap.id == targetUid) {
          targetDoc = snap;
          break;
        }
      }
      if (targetDoc != null &&
          targetDoc.exists &&
          targetDoc.data()?['connectionState'] != 'removed') {
        tx.update(targetDoc.reference, {
          'connectionState': 'removed',
          'isHost': false,
          'disconnectedAt': FieldValue.serverTimestamp(),
        });
      }

      final remainingActive = playerSnaps
          .where(
            (d) =>
                d.exists &&
                d.id != targetUid &&
                d.data()?['connectionState'] != 'removed',
          )
          .toList(growable: false)
        ..sort((a, b) {
          final aMs =
              (a.data()?['joinedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                  0;
          final bMs =
              (b.data()?['joinedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                  0;
          return aMs.compareTo(bMs);
        });

      final nextMembers =
          remainingActive.map((d) => d.id).toList(growable: false);
      final roomUpdates = <String, dynamic>{
        'memberUids': nextMembers,
        'playerCount': nextMembers.length,
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': _roomExpiryTimestamp(),
      };

      if (blockPlayer) {
        roomUpdates['blockedUids'] = FieldValue.arrayUnion([targetUid]);
      }

      if (nextMembers.isEmpty) {
        roomUpdates['status'] = 'finished';
        roomUpdates['endReason'] = 'expired';
        tx.update(roomRef, roomUpdates);
        if (codeSnap != null && codeSnap.exists) {
          tx.delete(codeRef!);
        }
        return;
      }

      if (room['hostUid'] == targetUid) {
        final nextHost = remainingActive.first;
        roomUpdates['hostUid'] = nextHost.id;
        tx.update(nextHost.reference, {'isHost': true});
      }

      final status = room['status'] as String?;
      if (nextMembers.length < 2 &&
          const {'countdown', 'playing', 'locked', 'voting', 'results'}
              .contains(status)) {
        roomUpdates['status'] = 'finished';
        roomUpdates['endReason'] = 'insufficient_players';
      }

      tx.update(roomRef, roomUpdates);
    });
  }

  @override
  Future<void> startGame(String roomId) async {
    final uid = _requireUid();
    final roomRef = _firestore.collection('rooms').doc(roomId);

    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists || roomSnap.data() == null) {
        throw const RoomNotFoundFailure();
      }
      final room = roomSnap.data()!;
      if (room['hostUid'] != uid) {
        throw const GenericFailure();
      }
      if (room['status'] != 'lobby') {
        throw const GameInProgressFailure();
      }

      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      if (memberUids.length < AppConstants.minPlayers ||
          memberUids.length > AppConstants.maxPlayers) {
        throw const ValidationFailure('At least 2 players are required to start.');
      }

      final language = (room['gameLanguage'] as String?) == 'ar'
          ? GameLanguage.ar
          : GameLanguage.en;
      final includeHard = (room['includeHardLetters'] as bool?) ?? false;
      final letter = LetterPool.pickNextLetter(
        language: language,
        includeHardLetters: includeHard,
        usedLetters: const <String>[],
      );

      final countdownEndAt = Timestamp.fromDate(
        DateTime.now().add(
          const Duration(seconds: AppConstants.countdownSeconds),
        ),
      );

      tx.set(roomRef.collection('rounds').doc('1'), {
        'roundNumber': 1,
        'letter': letter,
        'status': 'countdown',
        'countdownStartAt': FieldValue.serverTimestamp(),
        'countdownEndAt': countdownEndAt,
        'lockedAt': null,
        'votingEndAt': null,
        'finishedCount': 0,
        'firstFinisherUid': null,
        'winnerUid': null,
        'resolutionReason': null,
      });

      tx.update(roomRef, {
        'status': 'countdown',
        'currentRound': 1,
        'usedLetters': <String>[letter],
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': _roomExpiryTimestamp(),
      });
    });
  }

  @override
  Future<void> playAgain(String roomId) async {
    final uid = _requireUid();
    final roomRef = _firestore.collection('rooms').doc(roomId);
    final preSnap = await roomRef.get();
    if (!preSnap.exists || preSnap.data() == null) {
      throw const RoomNotFoundFailure();
    }
    final preRoom = preSnap.data()!;
    if (preRoom['hostUid'] != uid || preRoom['status'] != 'finished') {
      throw const GenericFailure();
    }

    final roundsSnap = await roomRef.collection('rounds').get();
    if (roundsSnap.docs.isNotEmpty) {
      final batch = _firestore.batch();
      for (final roundDoc in roundsSnap.docs) {
        final subsSnap =
            await roundDoc.reference.collection('submissions').get();
        for (final subDoc in subsSnap.docs) {
          batch.delete(subDoc.reference);
        }
        final votesSnap = await roundDoc.reference.collection('votes').get();
        for (final voteDoc in votesSnap.docs) {
          batch.delete(voteDoc.reference);
        }
        batch.delete(roundDoc.reference);
      }
      await batch.commit();
    }

    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists || roomSnap.data() == null) {
        throw const RoomNotFoundFailure();
      }
      final room = roomSnap.data()!;
      if (room['hostUid'] != uid || room['status'] != 'finished') {
        throw const GenericFailure();
      }

      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      final playerSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roomRef.collection('players').doc(m))),
      );

      for (final snap in playerSnaps) {
        if (snap.exists && snap.data()?['connectionState'] != 'removed') {
          tx.update(snap.reference, {'score': 0});
        }
      }

      tx.update(roomRef, {
        'status': 'lobby',
        'currentRound': 0,
        'usedLetters': <String>[],
        'endReason': null,
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': _roomExpiryTimestamp(),
      });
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
