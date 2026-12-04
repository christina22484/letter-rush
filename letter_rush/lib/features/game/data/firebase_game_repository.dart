import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/country_catalog.dart';
import '../../../core/utils/letter_pool.dart';
import '../../../core/utils/profanity_filter.dart';
import '../../../core/utils/text_normalizer.dart';
import '../../lobby/domain/room_models.dart';
import '../domain/game_models.dart';
import '../domain/game_repository.dart';

class FirebaseGameRepository implements GameRepository {
  FirebaseGameRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    required CountryCatalog countryCatalog,
  })  : _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId:
                  'ai-studio-android-letterru-a94035bd-2309-4256-ba9c-5ec9a8b2ea6c',
            ),
        _auth = auth ?? FirebaseAuth.instance,
        _countryCatalog = countryCatalog;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final CountryCatalog _countryCatalog;

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Authentication required.');
    }
    return uid;
  }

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
      'country': TextNormalizer.sanitize(country),
      'animal': TextNormalizer.sanitize(animal),
      'name': TextNormalizer.sanitize(name),
      'object': TextNormalizer.sanitize(object),
      'submittedAt': FieldValue.serverTimestamp(),
      'autoValid': false,
      'fieldStatus': const <String, String>{
        'country': 'invalid_auto',
        'animal': 'invalid_auto',
        'name': 'invalid_auto',
        'object': 'invalid_auto',
      },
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
    final uid = _requireUid();
    await _countryCatalog.ensureLoaded();

    final roomRef = _firestore.collection('rooms').doc(roomId);
    final roundRef = _roundDoc(roomId, roundNumber);
    final playerRef = roomRef.collection('players').doc(uid);
    final subRef = roundRef.collection('submissions').doc(uid);

    return _firestore.runTransaction((tx) async {
      final results = await Future.wait([
        tx.get(roomRef),
        tx.get(roundRef),
        tx.get(playerRef),
        tx.get(subRef),
      ]);
      final roomSnap = results[0];
      final roundSnap = results[1];
      final playerSnap = results[2];
      final existingSub = results[3];

      if (!roomSnap.exists ||
          roomSnap.data() == null ||
          !roundSnap.exists ||
          roundSnap.data() == null) {
        throw const RoomNotFoundFailure();
      }
      if (!playerSnap.exists ||
          playerSnap.data()?['connectionState'] == 'removed') {
        throw const GenericFailure();
      }

      final room = roomSnap.data()!;
      final round = roundSnap.data()!;
      final roundStatus = round['status'] as String?;

      if (!const {'countdown', 'playing', 'locked', 'voting'}
          .contains(roundStatus)) {
        throw const GenericFailure();
      }

      if (existingSub.exists &&
          ((existingSub.data()?['finishOrder'] as num?)?.toInt() ?? 0) > 0) {
        return FinishOutcome(
          locked: true,
          autoValid: (existingSub.data()?['autoValid'] as bool?) ?? false,
        );
      }

      final language = (room['gameLanguage'] as String?) == 'ar'
          ? GameLanguage.ar
          : GameLanguage.en;
      final letter = (round['letter'] as String?) ?? '';

      final validation = _validateSubmission(
        country: country,
        animal: animal,
        name: name,
        object: object,
        roundLetter: letter,
        language: language,
      );

      final currentFinishedCount =
          (round['finishedCount'] as num?)?.toInt() ?? 0;
      final isAlreadyLocked = round['lockedAt'] != null;

      if (!isAlreadyLocked && validation.allValid) {
        final votingEndAt = Timestamp.fromDate(
          DateTime.now().add(
            const Duration(milliseconds: 2000 + AppConstants.votingSeconds * 1000),
          ),
        );

        tx.set(subRef, {
          'uid': uid,
          'country': validation.sanitized[CategoryKey.country] ?? '',
          'animal': validation.sanitized[CategoryKey.animal] ?? '',
          'name': validation.sanitized[CategoryKey.name] ?? '',
          'object': validation.sanitized[CategoryKey.object] ?? '',
          'submittedAt': FieldValue.serverTimestamp(),
          'finishOrder': currentFinishedCount + 1,
          'autoValid': true,
          'fieldStatus': validation.serializedFieldStatus,
          'isWinner': false,
        });

        tx.update(roundRef, {
          'status': 'voting',
          'lockedAt': FieldValue.serverTimestamp(),
          'votingEndAt': votingEndAt,
          'firstFinisherUid': uid,
          'finishedCount': currentFinishedCount + 1,
        });

        tx.update(roomRef, {
          'status': 'voting',
          'lastActivityAt': FieldValue.serverTimestamp(),
        });

        return const FinishOutcome(locked: true, autoValid: true);
      }

      if (!isAlreadyLocked && !validation.allValid) {
        return FinishOutcome(
          locked: false,
          autoValid: false,
          errors: validation.errors,
        );
      }

      tx.set(subRef, {
        'uid': uid,
        'country': validation.sanitized[CategoryKey.country] ?? '',
        'animal': validation.sanitized[CategoryKey.animal] ?? '',
        'name': validation.sanitized[CategoryKey.name] ?? '',
        'object': validation.sanitized[CategoryKey.object] ?? '',
        'submittedAt': FieldValue.serverTimestamp(),
        'finishOrder': currentFinishedCount + 1,
        'autoValid': validation.allValid,
        'fieldStatus': validation.serializedFieldStatus,
        'isWinner': false,
      });

      tx.update(roundRef, {
        'finishedCount': currentFinishedCount + 1,
      });

      return FinishOutcome(
        locked: true,
        autoValid: validation.allValid,
        errors: validation.errors,
      );
    });
  }

  @override
  Future<void> castVote({
    required String roomId,
    required int roundNumber,
    required Map<String, Set<VotableCategory>> rejections,
  }) async {
    final uid = _requireUid();
    final cleanedRejections = <String, List<String>>{};
    for (final entry in rejections.entries) {
      if (entry.key != uid) {
        cleanedRejections[entry.key] =
            entry.value.map((e) => e.name).toSet().toList(growable: false);
      }
    }

    await _roundDoc(roomId, roundNumber).collection('votes').doc(uid).set({
      'voterUid': uid,
      'rejections': cleanedRejections,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> finalizeVoting({
    required String roomId,
    required int roundNumber,
  }) async {
    final uid = _requireUid();
    final roomRef = _firestore.collection('rooms').doc(roomId);
    final roundRef = _roundDoc(roomId, roundNumber);

    await _firestore.runTransaction((tx) async {
      final initial = await Future.wait([tx.get(roomRef), tx.get(roundRef)]);
      final roomSnap = initial[0];
      final roundSnap = initial[1];

      if (!roomSnap.exists ||
          roomSnap.data() == null ||
          !roundSnap.exists ||
          roundSnap.data() == null) {
        return;
      }

      final room = roomSnap.data()!;
      final round = roundSnap.data()!;
      final roundStatus = round['status'] as String?;
      if (roundStatus != 'voting' && roundStatus != 'locked') {
        return;
      }

      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      if (!memberUids.contains(uid)) {
        return;
      }

      final playerSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roomRef.collection('players').doc(m))),
      );
      final subSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roundRef.collection('submissions').doc(m))),
      );
      final voteSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roundRef.collection('votes').doc(m))),
      );

      final activePlayerUids = playerSnaps
          .where((s) => s.exists && s.data()?['connectionState'] != 'removed')
          .map((s) => s.id)
          .toList(growable: false);

      final votingEndTs = round['votingEndAt'] as Timestamp?;
      final allVoted = voteSnaps.where((v) => v.exists).length >=
          activePlayerUids.length;
      if (!allVoted &&
          votingEndTs != null &&
          DateTime.now().isBefore(votingEndTs.toDate())) {
        return;
      }

      final submissions = subSnaps
          .where((s) => s.exists && s.data() != null)
          .map((doc) {
        final s = doc.data()!;
        final rawStatus =
            (s['fieldStatus'] as Map<String, dynamic>?) ?? const {};
        return RoundSubmission(
          uid: doc.id,
          country: (s['country'] as String?) ?? '',
          animal: (s['animal'] as String?) ?? '',
          name: (s['name'] as String?) ?? '',
          object: (s['object'] as String?) ?? '',
          finishOrder: (s['finishOrder'] as num?)?.toInt() ?? 0,
          autoValid: (s['autoValid'] as bool?) ?? false,
          fieldStatus: {
            CategoryKey.country:
                _parseFieldStatus(rawStatus['country'] as String?),
            CategoryKey.animal:
                _parseFieldStatus(rawStatus['animal'] as String?),
            CategoryKey.name: _parseFieldStatus(rawStatus['name'] as String?),
            CategoryKey.object:
                _parseFieldStatus(rawStatus['object'] as String?),
          },
          isWinner: false,
          submittedAt: (s['submittedAt'] as Timestamp?)?.toDate(),
        );
      }).toList()
        ..sort((a, b) {
          final aMs = a.submittedAt?.millisecondsSinceEpoch ?? 0;
          final bMs = b.submittedAt?.millisecondsSinceEpoch ?? 0;
          if (aMs != bMs) {
            return aMs.compareTo(bMs);
          }
          return a.finishOrder.compareTo(b.finishOrder);
        });

      final votes = voteSnaps
          .where((v) => v.exists && v.data() != null)
          .map((doc) {
        final rawRej =
            (doc.data()!['rejections'] as Map<String, dynamic>?) ?? const {};
        final parsed = <String, Set<VotableCategory>>{};
        for (final entry in rawRej.entries) {
          parsed[entry.key] = (entry.value as List<dynamic>? ?? const [])
              .map((v) => _parseVotable(v as String?))
              .whereType<VotableCategory>()
              .toSet();
        }
        return RoundVote(voterUid: doc.id, rejections: parsed);
      }).toList(growable: false);

      final activeSet = activePlayerUids.toSet();
      String? winnerUid;
      String? firstAutoValidUid;

      for (final sub in submissions) {
        final nextStatus = Map<CategoryKey, FieldValidationStatus>.from(
          sub.fieldStatus,
        );
        final eligibleVoterCount =
            activeSet.where((id) => id != sub.uid).length;
        final majorityThreshold = (eligibleVoterCount ~/ 2) + 1;

        if (eligibleVoterCount > 0) {
          for (final cat in VotableCategory.values) {
            final catKey = switch (cat) {
              VotableCategory.animal => CategoryKey.animal,
              VotableCategory.name => CategoryKey.name,
              VotableCategory.object => CategoryKey.object,
            };
            if (nextStatus[catKey] != FieldValidationStatus.valid) {
              continue;
            }
            int rejectCount = 0;
            for (final vote in votes) {
              if (vote.voterUid == sub.uid ||
                  !activeSet.contains(vote.voterUid)) {
                continue;
              }
              if (vote.rejections[sub.uid]?.contains(cat) ?? false) {
                rejectCount += 1;
              }
            }
            if (rejectCount >= majorityThreshold) {
              nextStatus[catKey] = FieldValidationStatus.rejectedByVote;
            }
          }
        }

        if (sub.autoValid && firstAutoValidUid == null) {
          firstAutoValidUid = sub.uid;
        }

        final allFinalValid = CategoryKey.values.every(
              (c) => nextStatus[c] == FieldValidationStatus.valid,
            ) &&
            sub.finishOrder > 0;

        bool isWinner = false;
        if (allFinalValid && winnerUid == null) {
          winnerUid = sub.uid;
          isWinner = true;
        }

        tx.update(roundRef.collection('submissions').doc(sub.uid), {
          'fieldStatus': {
            'country': _serializeFieldStatus(nextStatus[CategoryKey.country]!),
            'animal': _serializeFieldStatus(nextStatus[CategoryKey.animal]!),
            'name': _serializeFieldStatus(nextStatus[CategoryKey.name]!),
            'object': _serializeFieldStatus(nextStatus[CategoryKey.object]!),
          },
          'isWinner': isWinner,
        });
      }

      if (winnerUid != null) {
        tx.update(roomRef.collection('players').doc(winnerUid), {
          'score': FieldValue.increment(1),
        });
      }

      final resolutionReason = winnerUid == null
          ? 'no_valid_answers'
          : (winnerUid == firstAutoValidUid ? 'first_valid' : 'fallback_valid');
      final nextRoomStatus =
          activePlayerUids.length < 2 ? 'finished' : 'results';

      tx.update(roundRef, {
        'status': 'results',
        'winnerUid': winnerUid,
        'resolutionReason': resolutionReason,
      });

      tx.update(roomRef, {
        'status': nextRoomStatus,
        'endReason':
            activePlayerUids.length < 2 ? 'insufficient_players' : null,
        'lastActivityAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> advanceRound(String roomId) async {
    final uid = _requireUid();
    final roomRef = _firestore.collection('rooms').doc(roomId);

    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists || roomSnap.data() == null) {
        throw const RoomNotFoundFailure();
      }
      final room = roomSnap.data()!;
      if (room['hostUid'] != uid || room['status'] != 'results') {
        throw const GenericFailure();
      }

      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      final playerSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roomRef.collection('players').doc(m))),
      );
      final activeCount = playerSnaps
          .where((s) => s.exists && s.data()?['connectionState'] != 'removed')
          .length;

      if (activeCount < 2) {
        tx.update(roomRef, {
          'status': 'finished',
          'endReason': 'insufficient_players',
          'lastActivityAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final currentRound = (room['currentRound'] as num?)?.toInt() ?? 0;
      final totalRounds = (room['totalRounds'] as num?)?.toInt() ?? 5;

      if (currentRound >= totalRounds) {
        tx.update(roomRef, {
          'status': 'finished',
          'endReason': 'completed',
          'lastActivityAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final nextRound = currentRound + 1;
      final usedLetters =
          (room['usedLetters'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      final language = (room['gameLanguage'] as String?) == 'ar'
          ? GameLanguage.ar
          : GameLanguage.en;
      final includeHard = (room['includeHardLetters'] as bool?) ?? false;
      final letter = LetterPool.pickNextLetter(
        language: language,
        includeHardLetters: includeHard,
        usedLetters: usedLetters,
      );

      final countdownEndAt = Timestamp.fromDate(
        DateTime.now().add(
          const Duration(seconds: AppConstants.countdownSeconds),
        ),
      );
      final expiresAt = Timestamp.fromDate(
        DateTime.now().add(
          const Duration(hours: AppConstants.roomExpirationHours),
        ),
      );

      tx.set(roomRef.collection('rounds').doc(nextRound.toString()), {
        'roundNumber': nextRound,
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
        'currentRound': nextRound,
        'usedLetters': <String>[...usedLetters, letter],
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': expiresAt,
      });
    });
  }

  _AutoValidationOutcome _validateSubmission({
    required String country,
    required String animal,
    required String name,
    required String object,
    required String roundLetter,
    required GameLanguage language,
  }) {
    final sanitized = <CategoryKey, String>{
      CategoryKey.country: TextNormalizer.sanitize(country),
      CategoryKey.animal: TextNormalizer.sanitize(animal),
      CategoryKey.name: TextNormalizer.sanitize(name),
      CategoryKey.object: TextNormalizer.sanitize(object),
    };

    final status = <CategoryKey, FieldValidationStatus>{
      CategoryKey.country: FieldValidationStatus.valid,
      CategoryKey.animal: FieldValidationStatus.valid,
      CategoryKey.name: FieldValidationStatus.valid,
      CategoryKey.object: FieldValidationStatus.valid,
    };

    final errors = <CategoryKey, String>{};

    for (final cat in CategoryKey.values) {
      final val = sanitized[cat] ?? '';
      if (val.isEmpty) {
        status[cat] = FieldValidationStatus.invalidAuto;
        errors[cat] = 'empty';
        continue;
      }
      if (TextNormalizer.normalizedLength(val, language) <
          AppConstants.minAnswerLength) {
        status[cat] = FieldValidationStatus.invalidAuto;
        errors[cat] = 'too_short';
        continue;
      }
      if (!TextNormalizer.startsWithLetter(val, roundLetter, language)) {
        status[cat] = FieldValidationStatus.invalidAuto;
        errors[cat] = 'wrong_letter';
        continue;
      }
      if (ProfanityFilter.containsProfanity(val)) {
        status[cat] = FieldValidationStatus.invalidAuto;
        errors[cat] = 'profanity';
        continue;
      }
      if (cat == CategoryKey.country &&
          !_countryCatalog.isValidCountry(val, language)) {
        status[cat] = FieldValidationStatus.invalidAuto;
        errors[cat] = 'invalid_country';
      }
    }

    return _AutoValidationOutcome(
      allValid: errors.isEmpty,
      sanitized: sanitized,
      serializedFieldStatus: {
        'country': _serializeFieldStatus(status[CategoryKey.country]!),
        'animal': _serializeFieldStatus(status[CategoryKey.animal]!),
        'name': _serializeFieldStatus(status[CategoryKey.name]!),
        'object': _serializeFieldStatus(status[CategoryKey.object]!),
      },
      errors: errors,
    );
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

  String _serializeFieldStatus(FieldValidationStatus status) {
    return switch (status) {
      FieldValidationStatus.valid => 'valid',
      FieldValidationStatus.invalidAuto => 'invalid_auto',
      FieldValidationStatus.rejectedByVote => 'rejected_by_vote',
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

  RoundResolutionReason? _parseReason(String? raw) {
    return switch (raw) {
      'first_valid' => RoundResolutionReason.firstValid,
      'fallback_valid' => RoundResolutionReason.fallbackValid,
      'no_valid_answers' => RoundResolutionReason.noValidAnswers,
      _ => null,
    };
  }
}

class _AutoValidationOutcome {
  const _AutoValidationOutcome({
    required this.allValid,
    required this.sanitized,
    required this.serializedFieldStatus,
    required this.errors,
  });

  final bool allValid;
  final Map<CategoryKey, String> sanitized;
  final Map<String, String> serializedFieldStatus;
  final Map<CategoryKey, String> errors;
}

final gameRepositoryProvider = Provider<GameRepository>((ref) {
  return FirebaseGameRepository(
    countryCatalog: ref.watch(countryCatalogProvider),
  );
});
