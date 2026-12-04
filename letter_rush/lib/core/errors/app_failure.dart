import 'package:firebase_core/firebase_core.dart';

import '../l10n/app_localizations.dart';

/// Typed failure hierarchy mapping backend/network errors to user-facing
/// localized messages without leaking internal stack traces.
sealed class AppFailure implements Exception {
  const AppFailure(this.messageKey);

  final String messageKey;

  String localizedMessage(AppLocalizations l10n) {
    return switch (this) {
      NetworkFailure() => l10n.statusOfflineMessage,
      RoomNotFoundFailure() => l10n.joinRoomNotFound,
      RoomFullFailure() => l10n.joinRoomFull,
      GameInProgressFailure() => l10n.joinRoomInProgress,
      BlockedFromRoomFailure() => l10n.joinRoomBlocked,
      ValidationFailure(:final customMessage) =>
        customMessage ?? l10n.statusErrorGeneric,
      GenericFailure(:final details) => details != null && details.isNotEmpty
          ? '${l10n.statusErrorGeneric}\n$details'
          : l10n.statusErrorGeneric,
    };
  }

  static AppFailure fromException(Object error) {
    if (error is AppFailure) {
      return error;
    }
    if (error is FirebaseException) {
      final msg = error.message?.toLowerCase() ?? '';
      return switch (error.code) {
        'unavailable' || 'deadline-exceeded' => const NetworkFailure(),
        'not-found' when !msg.contains('database') =>
          const RoomNotFoundFailure(),
        'resource-exhausted' when msg.contains('full') => const RoomFullFailure(),
        'permission-denied' when msg.contains('blocked') =>
          const BlockedFromRoomFailure(),
        'failed-precondition' when msg.contains('already') =>
          const GameInProgressFailure(),
        'invalid-argument' => ValidationFailure(error.message),
        _ => GenericFailure(
            '[${error.plugin}/${error.code}] ${error.message ?? error.toString()}',
          ),
      };
    }
    return GenericFailure(error.toString());
  }
}

class NetworkFailure extends AppFailure {
  const NetworkFailure() : super('offline');
}

class RoomNotFoundFailure extends AppFailure {
  const RoomNotFoundFailure() : super('room_not_found');
}

class RoomFullFailure extends AppFailure {
  const RoomFullFailure() : super('room_full');
}

class GameInProgressFailure extends AppFailure {
  const GameInProgressFailure() : super('game_in_progress');
}

class BlockedFromRoomFailure extends AppFailure {
  const BlockedFromRoomFailure() : super('blocked');
}

class ValidationFailure extends AppFailure {
  const ValidationFailure([this.customMessage]) : super('validation');
  final String? customMessage;
}

class GenericFailure extends AppFailure {
  const GenericFailure([this.details]) : super('generic');
  final String? details;
}
