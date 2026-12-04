import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/router/route_guard_state.dart';
import '../../../core/utils/analytics_service.dart';
import '../data/firebase_room_repository.dart';
import '../domain/room_models.dart';
import '../domain/room_repository.dart';

final serverClockOffsetMsProvider = StateProvider<int>((ref) => 0);

final roomStreamProvider =
    StreamProvider.autoDispose.family<GameRoom?, String>((ref, roomId) {
  return ref.watch(roomRepositoryProvider).watchRoom(roomId);
});

final playersStreamProvider =
    StreamProvider.autoDispose.family<List<RoomPlayer>, String>((ref, roomId) {
  return ref.watch(roomRepositoryProvider).watchPlayers(roomId);
});

@immutable
class RoomActionState {
  const RoomActionState({
    this.isBusy = false,
    this.failure,
  });

  final bool isBusy;
  final AppFailure? failure;

  RoomActionState copyWith({
    bool? isBusy,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return RoomActionState(
      isBusy: isBusy ?? this.isBusy,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}

class RoomController extends StateNotifier<RoomActionState> {
  RoomController({
    required RoomRepository roomRepository,
    required RouteGuardNotifier routeGuard,
    required Ref ref,
  })  : _roomRepository = roomRepository,
        _routeGuard = routeGuard,
        _ref = ref,
        super(const RoomActionState());

  final RoomRepository _roomRepository;
  final RouteGuardNotifier _routeGuard;
  final Ref _ref;

  Timer? _heartbeatTimer;
  StreamSubscription<GameRoom?>? _roomSubscription;

  Future<String?> createRoom({
    required GameLanguage gameLanguage,
    required int totalRounds,
    required bool includeHardLetters,
  }) async {
    final nickname = _routeGuard.state.nickname ?? '';
    state = state.copyWith(isBusy: true, clearFailure: true);

    try {
      final result = await _roomRepository.createRoom(
        nickname: nickname,
        gameLanguage: gameLanguage,
        totalRounds: totalRounds,
        includeHardLetters: includeHardLetters,
      );
      _attachToRoom(result.roomId);
      await _ref.read(telemetryServiceProvider).logEvent('room_created', {
        'language': gameLanguage.name,
        'rounds': totalRounds,
      });
      state = state.copyWith(isBusy: false);
      return result.roomId;
    } catch (error, stack) {
      await _ref
          .read(telemetryServiceProvider)
          .recordError(error, stack, reason: 'create_room');
      state = state.copyWith(
        isBusy: false,
        failure: AppFailure.fromException(error),
      );
      return null;
    }
  }

  Future<String?> joinRoom(String code) async {
    final nickname = _routeGuard.state.nickname ?? '';
    state = state.copyWith(isBusy: true, clearFailure: true);

    try {
      final roomId = await _roomRepository.joinRoom(
        code: code,
        nickname: nickname,
      );
      _attachToRoom(roomId);
      await _ref.read(telemetryServiceProvider).logEvent('room_joined');
      state = state.copyWith(isBusy: false);
      return roomId;
    } catch (error, stack) {
      await _ref
          .read(telemetryServiceProvider)
          .recordError(error, stack, reason: 'join_room');
      state = state.copyWith(
        isBusy: false,
        failure: AppFailure.fromException(error),
      );
      return null;
    }
  }

  void _attachToRoom(String roomId) {
    _detachRoomListeners();
    final uid = _routeGuard.state.uid;

    // Immediately sync route guard with lobby membership before snapshot arrives
    _routeGuard.setActiveRoom(
      roomId: roomId,
      phase: _routeGuard.state.activeRoomPhase ??
          // Authoritative phase updates via room snapshot below
          _defaultPhaseForJoin(),
    );

    _roomSubscription = _roomRepository.watchRoom(roomId).listen(
      (room) {
        if (room == null) {
          _detachRoomListeners();
          _routeGuard.clearActiveRoom();
          return;
        }
        final blocked = uid != null && room.blockedUids.contains(uid);
        if (blocked) {
          _detachRoomListeners();
          _routeGuard.setActiveRoom(
            roomId: room.id,
            phase: room.phase,
            isBlocked: true,
          );
          return;
        }
        _routeGuard.setActiveRoom(
          roomId: room.id,
          phase: room.phase,
          isBlocked: false,
        );
      },
      onError: (_) {
        _detachRoomListeners();
        _routeGuard.clearActiveRoom();
      },
    );

    _startHeartbeat(roomId);
  }

  RoomPhase _defaultPhaseForJoin() =>
      _routeGuard.state.activeRoomPhase ?? RoomPhase.lobby;

  void _startHeartbeat(String roomId) {
    unawaited(_pulseHeartbeat(roomId));
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: AppConstants.heartbeatIntervalSeconds),
      (_) => unawaited(_pulseHeartbeat(roomId)),
    );
  }

  Future<void> _pulseHeartbeat(String roomId) async {
    try {
      final serverNowMs = await _roomRepository.sendHeartbeat(roomId);
      final localMs = DateTime.now().millisecondsSinceEpoch;
      _ref.read(serverClockOffsetMsProvider.notifier).state =
          serverNowMs - localMs;
    } catch (_) {
      // Transient heartbeat failures are handled by 60s server grace period.
    }
  }

  Future<void> startGame(String roomId) async {
    state = state.copyWith(isBusy: true, clearFailure: true);
    try {
      await _roomRepository.startGame(roomId);
      state = state.copyWith(isBusy: false);
    } catch (error) {
      state = state.copyWith(
        isBusy: false,
        failure: AppFailure.fromException(error),
      );
    }
  }

  Future<void> kickPlayer(String roomId, String targetUid) async {
    state = state.copyWith(isBusy: true, clearFailure: true);
    try {
      await _roomRepository.kickPlayer(roomId: roomId, targetUid: targetUid);
      state = state.copyWith(isBusy: false);
    } catch (error) {
      state = state.copyWith(
        isBusy: false,
        failure: AppFailure.fromException(error),
      );
    }
  }

  Future<void> playAgain(String roomId) async {
    state = state.copyWith(isBusy: true, clearFailure: true);
    try {
      await _roomRepository.playAgain(roomId);
      state = state.copyWith(isBusy: false);
    } catch (error) {
      state = state.copyWith(
        isBusy: false,
        failure: AppFailure.fromException(error),
      );
    }
  }

  Future<void> leaveRoom(String roomId) async {
    _detachRoomListeners();
    _routeGuard.clearActiveRoom();
    try {
      await _roomRepository.leaveRoom(roomId);
    } catch (_) {
      // Local exit succeeds even if network drops during leave.
    }
  }

  void _detachRoomListeners() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    unawaited(_roomSubscription?.cancel());
    _roomSubscription = null;
  }

  void clearError() {
    state = state.copyWith(clearFailure: true);
  }

  @override
  void dispose() {
    _detachRoomListeners();
    super.dispose();
  }
}

final roomControllerProvider =
    StateNotifierProvider<RoomController, RoomActionState>((ref) {
  return RoomController(
    roomRepository: ref.watch(roomRepositoryProvider),
    routeGuard: ref.watch(routeGuardProvider),
    ref: ref,
  );
});
