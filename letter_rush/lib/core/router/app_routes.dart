/// Canonical route names, paths, and room phase mappings for `go_router`.
enum RoomPhase {
  lobby,
  countdown,
  playing,
  locked,
  voting,
  results,
  finished,
}

abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String auth = '/auth';
  static const String home = '/home';
  static const String createRoom = '/create-room';
  static const String joinRoom = '/join-room';
  static const String settings = '/settings';
  static const String privacyPolicy = '/settings/privacy';
  static const String contentPolicy = '/settings/content-policy';

  // Room-scoped paths guarded by active membership & authoritative phase
  static const String lobbyPattern = '/room/:roomId/lobby';
  static const String gamePattern = '/room/:roomId/game';
  static const String votingPattern = '/room/:roomId/voting';
  static const String roundResultsPattern = '/room/:roomId/results';
  static const String finalResultsPattern = '/room/:roomId/final';

  static String lobby(String roomId) => '/room/$roomId/lobby';
  static String game(String roomId) => '/room/$roomId/game';
  static String voting(String roomId) => '/room/$roomId/voting';
  static String roundResults(String roomId) => '/room/$roomId/results';
  static String finalResults(String roomId) => '/room/$roomId/final';

  /// Returns the single authoritative route path allowed for a room's [phase].
  static String pathForRoomPhase(String roomId, RoomPhase phase) {
    return switch (phase) {
      RoomPhase.lobby => lobby(roomId),
      RoomPhase.countdown || RoomPhase.playing || RoomPhase.locked => game(roomId),
      RoomPhase.voting => voting(roomId),
      RoomPhase.results => roundResults(roomId),
      RoomPhase.finished => finalResults(roomId),
    };
  }
}
