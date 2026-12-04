import 'game_models.dart';

/// Repository abstraction for real-time round state, submissions, and voting.
abstract class GameRepository {
  Stream<GameRound?> watchRound(String roomId, int roundNumber);
  Stream<List<RoundSubmission>> watchSubmissions(String roomId, int roundNumber);
  Stream<List<RoundVote>> watchVotes(String roomId, int roundNumber);

  Future<void> saveDraftAnswers({
    required String roomId,
    required int roundNumber,
    required String uid,
    required String country,
    required String animal,
    required String name,
    required String object,
  });

  Future<FinishOutcome> finishRound({
    required String roomId,
    required int roundNumber,
    required String country,
    required String animal,
    required String name,
    required String object,
  });

  Future<void> castVote({
    required String roomId,
    required int roundNumber,
    required Map<String, Set<VotableCategory>> rejections,
  });

  Future<void> finalizeVoting({
    required String roomId,
    required int roundNumber,
  });

  Future<void> advanceRound(String roomId);
}
