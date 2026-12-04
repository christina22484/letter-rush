import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_routes.dart';

/// Immutable snapshot used by `go_router` redirect guards to enforce
/// authentication, nickname setup, room membership, and phase ordering.
@immutable
class RouteGuardState {
  const RouteGuardState({
    this.isInitialized = false,
    this.isAuthenticated = false,
    this.uid,
    this.nickname,
    this.activeRoomId,
    this.activeRoomPhase,
    this.isBlockedFromActiveRoom = false,
  });

  final bool isInitialized;
  final bool isAuthenticated;
  final String? uid;
  final String? nickname;
  final String? activeRoomId;
  final RoomPhase? activeRoomPhase;
  final bool isBlockedFromActiveRoom;

  bool get hasValidProfile =>
      isAuthenticated &&
      uid != null &&
      nickname != null &&
      nickname!.trim().length >= 2;

  bool isMemberOfRoom(String roomId) =>
      activeRoomId != null &&
      activeRoomId == roomId &&
      !isBlockedFromActiveRoom;

  RouteGuardState copyWith({
    bool? isInitialized,
    bool? isAuthenticated,
    String? uid,
    String? nickname,
    String? activeRoomId,
    RoomPhase? activeRoomPhase,
    bool? isBlockedFromActiveRoom,
    bool clearRoom = false,
  }) {
    return RouteGuardState(
      isInitialized: isInitialized ?? this.isInitialized,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      uid: uid ?? this.uid,
      nickname: nickname ?? this.nickname,
      activeRoomId: clearRoom ? null : (activeRoomId ?? this.activeRoomId),
      activeRoomPhase:
          clearRoom ? null : (activeRoomPhase ?? this.activeRoomPhase),
      isBlockedFromActiveRoom:
          clearRoom ? false : (isBlockedFromActiveRoom ?? this.isBlockedFromActiveRoom),
    );
  }
}

/// Controls route-guard state transitions and notifies `go_router` on changes.
class RouteGuardNotifier extends ChangeNotifier {
  RouteGuardState _state = const RouteGuardState();

  RouteGuardState get state => _state;

  void setInitialized({
    required bool isAuthenticated,
    String? uid,
    String? nickname,
  }) {
    _state = _state.copyWith(
      isInitialized: true,
      isAuthenticated: isAuthenticated,
      uid: uid,
      nickname: nickname,
    );
    notifyListeners();
  }

  void setSignedInProfile({
    required String uid,
    required String nickname,
  }) {
    _state = _state.copyWith(
      isInitialized: true,
      isAuthenticated: true,
      uid: uid,
      nickname: nickname,
    );
    notifyListeners();
  }

  void setActiveRoom({
    required String roomId,
    required RoomPhase phase,
    bool isBlocked = false,
  }) {
    _state = _state.copyWith(
      activeRoomId: roomId,
      activeRoomPhase: phase,
      isBlockedFromActiveRoom: isBlocked,
    );
    notifyListeners();
  }

  void clearActiveRoom() {
    _state = _state.copyWith(clearRoom: true);
    notifyListeners();
  }

  void resetAuth() {
    _state = const RouteGuardState(isInitialized: true);
    notifyListeners();
  }
}

final routeGuardProvider = ChangeNotifierProvider<RouteGuardNotifier>((ref) {
  return RouteGuardNotifier();
});
