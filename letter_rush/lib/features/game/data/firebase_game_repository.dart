import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_routes.dart';
import '../domain/game_models.dart';
import '../domain/game_repository.dart';

class FirebaseGameRepository implements GameRepository {
  FirebaseGameRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'europe-west1');

  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  DocumentReference<Map<String, dynamic>> _roundDoc(
    String roomId,
    int roundNumber,
  ) {
    return _firestore
        .collection('rooms')
        .doc(roomId)
        .collection('rounds')
        .doc(roundNumber.toString());
  }

  @override
  Stream<GameRound?> watchRound(String roomId, int roundNumber) {
    if (roundNumber <= 0) {
      return Stream<GameRound?>.value(null);
    }
    return _roundDoc(roomId, roundNumber).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) {
        return null;
      }
      final d = snap.data()!;
      return GameRound(
        roundNumber: (d['roundNumber'] as num?)?.toInt() ?? roundNumber,
        letter: (d['letter'] as String?) ?? '',
        phase: _parsePhase(d['status'] as String?),
        countdownStartAt:
            (d['countdownStartAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        countdownEndAt:
            (d['countdownEndAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        finishedCount: (d['finishedCount'] as num?)?.toInt() ?? 0,
        lockedAt: (d['lockedAt'] as Timestamp?)?.toDate(),
        votingEndAt: (d['votingEndAt'] as Timestamp?)?.toDate(),
        firstFinisherUid: d['firstFinisherUid'] as String?,
        winnerUid: d['winnerUid'] as String?,
        resolutionReason: _parseReason(d['resolutionReason'] as String?),
      );
    });
  }

  @override
  Stream<List<RoundSubmission>> watchSubmissions(String roomId, int roundNumber) {
    if (roundNumber <= 0) {
      return Stream<List<RoundSubmission>>.value(const []);
    }
    return _roundDoc(roomId, roundNumber)
        .collection('submissions')
        .snapshots()
        .map((snap) {
      return snap.docs.map((doc) {
        final d = doc.data();
        final rawStatus = (d['fieldStatus'] as Map<String, dynamic>?) ?? const {};
        return RoundSubmission(
          uid: doc.id,
          country: (d['country'] as String?) ?? '',
          animal: (d['animal'] as String?) ?? '',
          name: (d['name'] as String?) ?? '',
          object: (d['object'] as String?) ?? '',
          finishOrder: (d['finishOrder'] as num?)?.toInt() ?? 0,
          autoValid: (d['autoValid'] as bool?) ?? false,
          fieldStatus: {
            CategoryKey.country: _parseFieldStatus(rawStatus['country'] as String?),
            CategoryKey.animal: _parseFieldStatus(rawStatus['animal'] as String?),
            CategoryKey.name: _parseFieldStatus(rawStatus['name'] as String?),
            CategoryKey.object: _parseFieldStatus(rawStatus['object'] as String?),
          },
          isWinner: (d['isWinner'] as bool?) ?? false,
          submittedAt: (d['submittedAt'] as Timestamp?)?.toDate(),
        );
      }).toList()
        ..sort((a, b) => a.finishOrder.compareTo(b.finishOrder));
    });
  }

  @override
  Stream<List<RoundVote>> watchVotes(String roomId, int roundNumber) {
    if (roundNumber <= 0) {
      return Stream<List<RoundVote>>.value(const []);
    }
    return _roundDoc(roomId, roundNumber)
        .collection('votes')
        .snapshots()
        .map((snap) {
      return snap.docs.map((doc) {
        final d = doc.data();
        final rawRej = (d['rejections'] as Map<String, dynamic>?) ?? const {};
        final parsed = <String, Set<VotableCategory>>{};
        for (final entry in rawRej.entries) {
          final cats = (entry.value as List<dynamic>? ?? const [])
              .map((v) => _parseVotable(v as String?))
              .whereType<VotableCategory>()
              .toSet();
          parsed[entry.key] = cats;
        }
        return RoundVote(voterUid: doc.id, rejections: parsed);
      }).toList();
    });
  }

  @override
  Future<void> saveDraftAnswers({
    required String roomId,
    required int roundNumber,
    required String uid,
    required String country,
    required String animal,
    required String name,
    required String object,
  }) async {
    await _roundDoc(roomId, roundNumber).collection('submissions').doc(uid).set({
      'uid': uid,
      'country': country.trim(),
      'animal': animal.trim(),
      'name': name.trim(),
      'object': object.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      'autoValid': false,
      'isWinner': false,
      'finishOrder': 0,
    });
  }

  @override
  Future<FinishOutcome> finishRound({
    required String roomId,
    required int roundNumber,
    required String country,
    required String animal,
    required String name,
    required String object,
  }) async {
    final callable = _functions.httpsCallable('finishRound');
    final res = await callable.call<Map<String, dynamic>>({
      'roomId': roomId,
      'roundNumber': roundNumber,
      'country': country,
      'animal': animal,
      'name': name,
      'object': object,
    });
    final d = res.data;
    final rawErrors = (d['errors'] as Map<String, dynamic>?) ?? const {};
    final errors = <CategoryKey, String>{};
    for (final entry in rawErrors.entries) {
      final key = _parseCategoryKey(entry.key);
      if (key != null && entry.value is String) {
        errors[key] = entry.value as String;
      }
    }
    return FinishOutcome(
      locked: (d['locked'] as bool?) ?? false,
      autoValid: (d['autoValid'] as bool?) ?? false,
      errors: errors,
    );
  }

  @override
  Future<void> castVote({
    required String roomId,
    required int roundNumber,
    required Map<String, Set<VotableCategory>> rejections,
  }) async {
    final payload = <String, List<String>>{};
    for (final entry in rejections.entries) {
      payload[entry.key] = entry.value.map((e) => e.name).toList();
    }
    await _functions.httpsCallable('castVote').call<Map<String, dynamic>>({
      'roomId': roomId,
      'roundNumber': roundNumber,
      'rejections': payload,
    });
  }

  @override
  Future<void> finalizeVoting({
    required String roomId,
    required int roundNumber,
  }) async {
    await _functions.httpsCallable('finalizeVoting').call<Map<String, dynamic>>({
      'roomId': roomId,
      'roundNumber': roundNumber,
    });
  }

  @override
  Future<void> advanceRound(String roomId) async {
    await _functions.httpsCallable('advanceRound').call<Map<String, dynamic>>({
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

  FieldValidationStatus _parseFieldStatus(String? raw) {
    return switch (raw) {
      'invalid_auto' => FieldValidationStatus.invalidAuto,
      'rejected_by_vote' => FieldValidationStatus.rejectedByVote,
      _ => FieldValidationStatus.valid,
    };
  }

  VotableCategory? _parseVotable(String? raw) {
    return switch (raw) {
      'animal' => VotableCategory.animal,
      'name' => VotableCategory.name,
      'object' => VotableCategory.object,
      _ => null,
    };
  }

  CategoryKey? _parseCategoryKey(String raw) {
    return switch (raw) {
      'country' => CategoryKey.country,
      'animal' => CategoryKey.animal,
      'name' => CategoryKey.name,
      'object' => CategoryKey.object,
      _ => null,
    };
  }

  RoundResolutionReason? _parseReason(String? raw) {
    return switch (raw) {
      'first_valid' => RoundResolutionReason.firstValid,
      'fallback_valid' => RoundResolutionReason.fallbackValid,
      'no_valid_answers' => RoundResolutionReason.noValidAnswers,
      _ => null,
    };
  }
}

final gameRepositoryProvider = Provider<GameRepository>((ref) {
  return FirebaseGameRepository();
});
