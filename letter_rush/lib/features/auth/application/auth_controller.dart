import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_logger.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/security/secure_preferences.dart';
import '../../../core/utils/analytics_service.dart';
import '../../../core/utils/country_catalog.dart';
import '../../../core/utils/profanity_filter.dart';
import '../../../core/utils/text_normalizer.dart';
import '../data/firebase_auth_repository.dart';
import '../domain/auth_repository.dart';

@immutable
class AuthUiState {
  const AuthUiState({
    this.isSubmitting = false,
    this.failure,
    this.cachedNickname,
  });

  final bool isSubmitting;
  final AppFailure? failure;
  final String? cachedNickname;

  AuthUiState copyWith({
    bool? isSubmitting,
    AppFailure? failure,
    bool clearFailure = false,
    String? cachedNickname,
  }) {
    return AuthUiState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      failure: clearFailure ? null : (failure ?? this.failure),
      cachedNickname: cachedNickname ?? this.cachedNickname,
    );
  }
}

class AuthController extends StateNotifier<AuthUiState> {
  AuthController({
    required AuthRepository authRepository,
    required PreferencesNotifier preferencesNotifier,
    required PreferencesRepository preferencesRepository,
    required RouteGuardNotifier routeGuard,
    required CountryCatalog countryCatalog,
    required TelemetryService telemetry,
  })  : _authRepository = authRepository,
        _preferencesNotifier = preferencesNotifier,
        _preferencesRepository = preferencesRepository,
        _routeGuard = routeGuard,
        _countryCatalog = countryCatalog,
        _telemetry = telemetry,
        super(const AuthUiState());

  final AuthRepository _authRepository;
  final PreferencesNotifier _preferencesNotifier;
  final PreferencesRepository _preferencesRepository;
  final RouteGuardNotifier _routeGuard;
  final CountryCatalog _countryCatalog;
  final TelemetryService _telemetry;

  /// Loads encrypted preferences, country catalogs, and restores existing auth.
  Future<void> bootstrap() async {
    try {
      await _preferencesNotifier.initialize();
      await _countryCatalog.ensureLoaded();
      final cachedNick = await _preferencesRepository.loadCachedNickname();
      final current = _authRepository.currentUser;

      state = state.copyWith(cachedNickname: cachedNick ?? current?.nickname);

      if (current != null &&
          (cachedNick ?? current.nickname)?.trim().length != null &&
          (cachedNick ?? current.nickname)!.trim().length >= 2) {
        _routeGuard.setSignedInProfile(
          uid: current.uid,
          nickname: (cachedNick ?? current.nickname)!.trim(),
        );
      } else {
        _routeGuard.setInitialized(
          isAuthenticated: current != null,
          uid: current?.uid,
          nickname: cachedNick,
        );
      }
    } catch (error, stack) {
      AppLogger.warn('AuthBootstrap', 'Bootstrap fallback activated');
      await _telemetry.recordError(error, stack, reason: 'auth_bootstrap');
      _routeGuard.setInitialized(isAuthenticated: false);
    }
  }

  /// Validates nickname format & profanity, signs in anonymously, and unlocks Home.
  Future<bool> submitNickname(String rawNickname) async {
    final clean = TextNormalizer.sanitize(rawNickname);
    if (clean.length < 2 || clean.length > 20) {
      state = state.copyWith(
        failure: const ValidationFailure('Nickname length invalid'),
      );
      return false;
    }
    if (!TextNormalizer.isValidNicknameFormat(clean) ||
        ProfanityFilter.containsProfanity(clean)) {
      state = state.copyWith(
        failure: const ValidationFailure('Nickname rejected'),
      );
      return false;
    }

    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      final user = await _authRepository.signInWithNickname(clean);
      state = state.copyWith(isSubmitting: false, cachedNickname: user.nickname);
      _routeGuard.setSignedInProfile(
        uid: user.uid,
        nickname: user.nickname ?? clean,
      );
      await _telemetry.logEvent('auth_completed');
      return true;
    } catch (error, stack) {
      await _telemetry.recordError(error, stack, reason: 'sign_in');
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromException(error),
      );
      return false;
    }
  }

  /// Permanently deletes the anonymous Firebase account, room membership, and local data.
  Future<bool> deleteMyData() async {
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      await _authRepository.deleteAccountAndData();
      await _preferencesNotifier.resetAll();
      _routeGuard.resetAuth();
      state = const AuthUiState();
      return true;
    } catch (error, stack) {
      await _telemetry.recordError(error, stack, reason: 'delete_account');
      state = state.copyWith(
        isSubmitting: false,
        failure: AppFailure.fromException(error),
      );
      return false;
    }
  }

  void clearError() {
    state = state.copyWith(clearFailure: true);
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthUiState>((ref) {
  return AuthController(
    authRepository: ref.watch(authRepositoryProvider),
    preferencesNotifier: ref.watch(preferencesProvider.notifier),
    preferencesRepository: ref.watch(preferencesRepositoryProvider),
    routeGuard: ref.watch(routeGuardProvider),
    countryCatalog: ref.watch(countryCatalogProvider),
    telemetry: ref.watch(telemetryServiceProvider),
  );
});
