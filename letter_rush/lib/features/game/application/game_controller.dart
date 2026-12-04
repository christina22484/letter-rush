import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/country_catalog.dart';
import '../../../core/utils/feedback_service.dart';
import '../../../core/utils/profanity_filter.dart';
import '../../../core/utils/text_normalizer.dart';
import '../../lobby/domain/room_models.dart';
import '../data/firebase_game_repository.dart';
import '../domain/game_models.dart';
import '../domain/game_repository.dart';

final roundStreamProvider = StreamProvider.autoDispose
    .family<GameRound?, ({String roomId, int roundNumber})>((ref, key) {
  return ref.watch(gameRepositoryProvider).watchRound(key.roomId, key.roundNumber);
});

final submissionsStreamProvider = StreamProvider.autoDispose
    .family<List<RoundSubmission>, ({String roomId, int roundNumber})>((ref, key) {
  return ref
      .watch(gameRepositoryProvider)
      .watchSubmissions(key.roomId, key.roundNumber);
});

final votesStreamProvider = StreamProvider.autoDispose
    .family<List<RoundVote>, ({String roomId, int roundNumber})>((ref, key) {
  return ref.watch(gameRepositoryProvider).watchVotes(key.roomId, key.roundNumber);
});

/// Client-side answer validation error codes mapped to localized labels in UI.
enum ClientFieldError {
  empty,
  tooShort,
  wrongLetter,
  invalidCountry,
  profanity,
}

/// Pure pre-validation logic mirroring server auto-checks so players get
/// immediate visual feedback while typing and before submitting.
abstract final class RoundPreValidator {
  static Map<CategoryKey, ClientFieldError> validateAll({
    required String country,
    required String animal,
    required String name,
    required String object,
    required String roundLetter,
    required GameLanguage language,
    required CountryCatalog countryCatalog,
  }) {
    final values = <CategoryKey, String>{
      CategoryKey.country: country,
      CategoryKey.animal: animal,
      CategoryKey.name: name,
      CategoryKey.object: object,
    };

    final errors = <CategoryKey, ClientFieldError>{};
    for (final entry in values.entries) {
      final err = validateSingleField(
        category: entry.key,
        rawValue: entry.value,
        roundLetter: roundLetter,
        language: language,
        countryCatalog: countryCatalog,
      );
      if (err != null) {
        errors[entry.key] = err;
      }
    }
    return errors;
  }

  static ClientFieldError? validateSingleField({
    required CategoryKey category,
    required String rawValue,
    required String roundLetter,
    required GameLanguage language,
    required CountryCatalog countryCatalog,
  }) {
    final clean = TextNormalizer.sanitize(rawValue);
    if (clean.isEmpty) {
      return ClientFieldError.empty;
    }
    if (TextNormalizer.normalizedLength(clean, language) <
        AppConstants.minAnswerLength) {
      return ClientFieldError.tooShort;
    }
    if (!TextNormalizer.startsWithLetter(clean, roundLetter, language)) {
      return ClientFieldError.wrongLetter;
    }
    if (ProfanityFilter.containsProfanity(clean)) {
      return ClientFieldError.profanity;
    }
    if (category == CategoryKey.country &&
        !countryCatalog.isValidCountry(clean, language)) {
      return ClientFieldError.invalidCountry;
    }
    return null;
  }
}

@immutable
class GameActionState {
  const GameActionState({
    this.isSubmitting = false,
    this.fieldErrors = const <CategoryKey, ClientFieldError>{},
    this.failure,
  });

  final bool isSubmitting;
  final Map<CategoryKey, ClientFieldError> fieldErrors;
  final AppFailure? failure;

  GameActionState copyWith({
    bool? isSubmitting,
    Map<CategoryKey, ClientFieldError>? fieldErrors,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return GameActionState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      fieldErrors: fieldErrors ?? this.fieldErrors,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}

class GameController extends StateNotifier<GameActionState> {
  GameController({
    required GameRepository gameRepository,
    required CountryCatalog countryCatalog,
    required FeedbackService feedbackService,
  })  : _gameRepository = gameRepository,
        _countryCatalog = countryCatalog,
        _feedback = feedbackService,
        super(const GameActionState());

  final GameRepository _gameRepository;
  final CountryCatalog _countryCatalog;
  final FeedbackService _feedback;

  Future<bool> submitFinish({
    required String roomId,
    required int roundNumber,
    required String roundLetter,
    required GameLanguage language,
    required String country,
    required String animal,
    required String name,
    required String object,
  }) async {
    final localErrors = RoundPreValidator.validateAll(
      country: country,
      animal: animal,
      name: name,
      object: object,
      roundLetter: roundLetter,
      language: language,
      countryCatalog: _countryCatalog,
    );

    if (localErrors.isNotEmpty) {
      state = state.copyWith(fieldErrors: localErrors, clearFailure: true);
      return false;
    }

    state = state.copyWith(
      isSubmitting: true,
      fieldErrors: const {},
      clearFailure: true,
    );

    try {
      final outcome = await _gameRepository.finishRound(
        roomId: roomId,
        roundNumber: roundNumber,
        country: country,
        animal: animal,
        name: name,
        object: object,
      );

      if (!outcome.locked && !outcome.autoValid) {
        final mapped = <CategoryKey, ClientFieldError>{};
        for (final entry in outcome.errors.entries) {
          mapped[entry.key] = _mapServerError(entry.value);
        }
        state = state.copyWith(isSubmitting: false, fieldErrors: mapped);
        return false;
      }

      await _feedback.triggerImpact(heavy: true);
      await _feedback.playSfx(GameSfx.finishLock);
      state = state.copyWith(isSubmitting: false);
      return true;
    } catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromException(error),
      );
      return false;
    }
  }

  /// Flushes a non-finisher's current draft answers immediately when the round locks.
  Future<void> flushCurrentAnswers({
    required String roomId,
    required int roundNumber,
    required String country,
    required String animal,
    required String name,
    required String object,
  }) async {
    try {
      await _gameRepository.finishRound(
        roomId: roomId,
        roundNumber: roundNumber,
        country: country,
        animal: animal,
        name: name,
        object: object,
      );
    } catch (_) {
      // Safe best-effort flush; server prevents duplicates or late writes.
    }
  }

  Future<void> castVote({
    required String roomId,
    required int roundNumber,
    required Map<String, Set<VotableCategory>> rejections,
  }) async {
    try {
      await _gameRepository.castVote(
        roomId: roomId,
        roundNumber: roundNumber,
        rejections: rejections,
      );
    } catch (error) {
      state = state.copyWith(failure: AppFailure.fromException(error));
    }
  }

  Future<void> finalizeVoting({
    required String roomId,
    required int roundNumber,
  }) async {
    try {
      await _gameRepository.finalizeVoting(
        roomId: roomId,
        roundNumber: roundNumber,
      );
    } catch (_) {
      // Idempotent; server or another client may finalize first.
    }
  }

  Future<void> advanceRound(String roomId) async {
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      await _gameRepository.advanceRound(roomId);
      state = state.copyWith(isSubmitting: false);
    } catch (error) {
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromException(error),
      );
    }
  }

  void clearFieldError(CategoryKey category) {
    if (!state.fieldErrors.containsKey(category)) {
      return;
    }
    final next = Map<CategoryKey, ClientFieldError>.from(state.fieldErrors)
      ..remove(category);
    state = state.copyWith(fieldErrors: next);
  }

  ClientFieldError _mapServerError(String code) {
    return switch (code) {
      'empty' => ClientFieldError.empty,
      'too_short' => ClientFieldError.tooShort,
      'wrong_letter' => ClientFieldError.wrongLetter,
      'profanity' => ClientFieldError.profanity,
      _ => ClientFieldError.invalidCountry,
    };
  }
}

final gameControllerProvider =
    StateNotifierProvider<GameController, GameActionState>((ref) {
  return GameController(
    gameRepository: ref.watch(gameRepositoryProvider),
    countryCatalog: ref.watch(countryCatalogProvider),
    feedbackService: ref.watch(feedbackServiceProvider),
  );
});
