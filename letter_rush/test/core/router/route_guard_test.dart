import 'package:flutter_test/flutter_test.dart';
import 'package:letter_rush/core/router/app_router.dart';
import 'package:letter_rush/core/router/app_routes.dart';
import 'package:letter_rush/core/router/route_guard_state.dart';

void main() {
  group('evaluateRouteRedirect', () {
    test('redirects to splash while uninitialized', () {
      const guard = RouteGuardState(isInitialized: false);

      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.home),
        AppRoutes.splash,
      );
      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.splash),
        isNull,
      );
    });

    test('redirects unauthenticated user to auth except policy pages', () {
      const guard = RouteGuardState(
        isInitialized: true,
        isAuthenticated: false,
      );

      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.home),
        AppRoutes.auth,
      );
      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.lobby('room12345678'),
        ),
        AppRoutes.auth,
      );
      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.privacyPolicy),
        isNull,
      );
    });

    test('redirects authenticated user away from splash and auth to home', () {
      const guard = RouteGuardState(
        isInitialized: true,
        isAuthenticated: true,
        uid: 'user_1',
        nickname: 'PlayerOne',
      );

      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.splash),
        AppRoutes.home,
      );
      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.auth),
        AppRoutes.home,
      );
      expect(
        evaluateRouteRedirect(guard: guard, location: AppRoutes.home),
        isNull,
      );
    });

    test('blocks deep link into unjoined or invalid room', () {
      const guard = RouteGuardState(
        isInitialized: true,
        isAuthenticated: true,
        uid: 'user_1',
        nickname: 'PlayerOne',
        activeRoomId: 'room12345678',
        activeRoomPhase: RoomPhase.lobby,
      );

      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.game('otherRoom9999'),
        ),
        AppRoutes.home,
      );
      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.game('bad'),
        ),
        AppRoutes.home,
      );
    });

    test('blocks blocked player from room', () {
      const guard = RouteGuardState(
        isInitialized: true,
        isAuthenticated: true,
        uid: 'user_1',
        nickname: 'PlayerOne',
        activeRoomId: 'room12345678',
        activeRoomPhase: RoomPhase.lobby,
        isBlockedFromActiveRoom: true,
      );

      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.lobby('room12345678'),
        ),
        AppRoutes.home,
      );
    });

    test('enforces authoritative room phase and prevents skipping steps', () {
      const guard = RouteGuardState(
        isInitialized: true,
        isAuthenticated: true,
        uid: 'user_1',
        nickname: 'PlayerOne',
        activeRoomId: 'room12345678',
        activeRoomPhase: RoomPhase.playing,
      );

      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.finalResults('room12345678'),
        ),
        AppRoutes.game('room12345678'),
      );
      expect(
        evaluateRouteRedirect(
          guard: guard,
          location: AppRoutes.game('room12345678'),
        ),
        isNull,
      );
    });
  });
}
