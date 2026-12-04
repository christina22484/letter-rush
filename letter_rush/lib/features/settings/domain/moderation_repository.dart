/// Repository abstraction for reporting abusive players or content.
abstract class ModerationRepository {
  Future<void> reportPlayer({
    required String reportedUid,
    required String roomId,
    required int roundNumber,
    required String reason,
    required String contentExcerpt,
  });
}
