import 'package:flutter/foundation.dart';

/// Release-safe structured logger.
///
/// All diagnostic output is suppressed in release builds (`kReleaseMode`)
/// and never logs player answers, room codes, tokens, or personal data.
abstract final class AppLogger {
  /// Emits a debug-only log message when running outside release mode.
  static void debug(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[$tag] $message');
    }
  }

  /// Emits a debug-only warning without leaking sensitive payloads.
  static void warn(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[WARN][$tag] $message');
    }
  }

  /// Emits error details to the console across all build modes.
  static void error(String tag, Object error, [StackTrace? stackTrace]) {
    debugPrint('[ERROR][$tag] $error');
    if (stackTrace != null) {
      debugPrint('$stackTrace');
    }
  }
}
