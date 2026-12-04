import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_logger.dart';

/// Zero-PII Analytics & Crashlytics facade.
///
/// Logs strictly anonymized gameplay milestones (never nicknames, room codes,
/// answers, UIDs, or device identifiers).
abstract class TelemetryService {
  Future<void> logEvent(String name, [Map<String, Object>? parameters]);
  Future<void> recordError(Object error, StackTrace stack, {String? reason});
}

class FirebaseTelemetryService implements TelemetryService {
  FirebaseTelemetryService({
    FirebaseAnalytics? analytics,
    FirebaseCrashlytics? crashlytics,
  })  : _analytics = analytics,
        _crashlytics = crashlytics;

  final FirebaseAnalytics? _analytics;
  final FirebaseCrashlytics? _crashlytics;

  @override
  Future<void> logEvent(String name, [Map<String, Object>? parameters]) async {
    try {
      await _analytics?.logEvent(name: name, parameters: parameters);
    } catch (_) {
      AppLogger.debug('Telemetry', 'Analytics skipped');
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    String? reason,
  }) async {
    if (kDebugMode) {
      AppLogger.warn('Telemetry', reason ?? 'Non-fatal error');
    }
    try {
      await _crashlytics?.recordError(error, stack, reason: reason);
    } catch (_) {
      // No-op in test or pre-init environments.
    }
  }
}

final telemetryServiceProvider = Provider<TelemetryService>((ref) {
  return FirebaseTelemetryService(
    analytics: FirebaseAnalytics.instance,
    crashlytics: kIsWeb ? null : FirebaseCrashlytics.instance,
  );
});
