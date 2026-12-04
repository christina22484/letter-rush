import 'package:equatable/equatable.dart';

import '../../../core/router/app_routes.dart';

enum CategoryKey { country, animal, name, object }

enum VotableCategory { animal, name, object }

enum FieldValidationStatus { valid, invalidAuto, rejectedByVote }

enum RoundResolutionReason { firstValid, fallbackValid, noValidAnswers }

/// Round document `rooms/{roomId}/rounds/{roundNumber}`.
class GameRound extends Equatable {
  const GameRound({
    required this.roundNumber,
    required this.letter,
    required this.phase,
    required this.countdownStartAt,
    required this.countdownEndAt,
    required this.finishedCount,
    this.lockedAt,
    this.votingEndAt,
    this.firstFinisherUid,
    this.winnerUid,
    this.resolutionReason,
  });

  final int roundNumber;
  final String letter;
  final RoomPhase phase;
  final DateTime countdownStartAt;
  final DateTime countdownEndAt;
  final int finishedCount;
  final DateTime? lockedAt;
  final DateTime? votingEndAt;
  final String? firstFinisherUid;
  final String? winnerUid;
  final RoundResolutionReason? resolutionReason;

  bool get isLocked => lockedAt != null;

  @override
  List<Object?> get props => [
        roundNumber,
        letter,
        phase,
        countdownStartAt,
        countdownEndAt,
        finishedCount,
        lockedAt,
        votingEndAt,
        firstFinisherUid,
        winnerUid,
        resolutionReason,
      ];
}

/// Player answer record `rooms/{roomId}/rounds/{roundNumber}/submissions/{uid}`.
class RoundSubmission extends Equatable {
  const RoundSubmission({
    required this.uid,
    required this.country,
    required this.animal,
    required this.name,
    required this.object,
    required this.finishOrder,
    required this.autoValid,
    required this.fieldStatus,
    required this.isWinner,
    this.submittedAt,
  });

  final String uid;
  final String country;
  final String animal;
  final String name;
  final String object;
  final int finishOrder;
  final bool autoValid;
  final Map<CategoryKey, FieldValidationStatus> fieldStatus;
  final bool isWinner;
  final DateTime? submittedAt;

  String valueFor(CategoryKey category) {
    return switch (category) {
      CategoryKey.country => country,
      CategoryKey.animal => animal,
      CategoryKey.name => name,
      CategoryKey.object => object,
    };
  }

  FieldValidationStatus statusFor(CategoryKey category) {
    return fieldStatus[category] ?? FieldValidationStatus.valid;
  }

  @override
  List<Object?> get props => [
        uid,
        country,
        animal,
        name,
        object,
        finishOrder,
        autoValid,
        fieldStatus,
        isWinner,
        submittedAt,
      ];
}

/// Peer vote record `rooms/{roomId}/rounds/{roundNumber}/votes/{voterUid}`.
class RoundVote extends Equatable {
  const RoundVote({
    required this.voterUid,
    required this.rejections,
  });

  final String voterUid;
  final Map<String, Set<VotableCategory>> rejections;

  @override
  List<Object?> get props => [voterUid, rejections];
}

/// Outcome returned from `finishRound` Cloud Function.
class FinishOutcome extends Equatable {
  const FinishOutcome({
    required this.locked,
    required this.autoValid,
    this.errors = const <CategoryKey, String>{},
  });

  final bool locked;
  final bool autoValid;
  final Map<CategoryKey, String> errors;

  @override
  List<Object?> get props => [locked, autoValid, errors];
}
