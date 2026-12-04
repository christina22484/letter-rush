/// Application-wide constants for Letter Rush.
///
/// Centralizes layout breakpoints, room limits, timings, and policy URLs
/// without storing any secrets or environment credentials.
abstract final class AppConstants {
  // Responsive Material 3 window width breakpoints (dp)
  static const double compactMaxWidth = 600.0;
  static const double mediumMaxWidth = 840.0;
  static const double maxReadableContentWidth = 640.0;

  // Accessibility minimum interactive touch target (dp)
  static const double minTouchTarget = 48.0;

  // Room & gameplay constraints (mirrored authoritatively in Cloud Functions)
  static const int minPlayers = 2;
  static const int maxPlayers = 5;
  static const int defaultRounds = 5;
  static const int minRounds = 1;
  static const int maxRounds = 20;
  static const int roomCodeLength = 6;

  // Nickname & answer length limits
  static const int minNicknameLength = 2;
  static const int maxNicknameLength = 20;
  static const int minAnswerLength = 2;
  static const int maxAnswerLength = 40;

  // Synchronized phase timings
  static const int countdownSeconds = 3;
  static const int votingSeconds = 10;
  static const int disconnectGraceSeconds = 60;
  static const int heartbeatIntervalSeconds = 15;
  static const int roomExpirationHours = 2;
  static const int minHumanFinishMs = 1000;

  // Hosted policy URL placeholder (replace with live HTTPS URL before store release)
  static const String privacyPolicyUrl =
      'https://example.com/letter-rush/privacy-policy';
}
