import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/game/presentation/game_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/lobby/presentation/create_room_screen.dart';
import '../../features/lobby/presentation/join_room_screen.dart';
import '../../features/lobby/presentation/lobby_screen.dart';
import '../../features/results/presentation/final_results_screen.dart';
import '../../features/results/presentation/round_results_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/voting/presentation/voting_screen.dart';
import '../config/app_logger.dart';
import '../widgets/state_views.dart';
import 'app_routes.dart';
import 'route_guard_state.dart';

final RegExp _validRoomIdPattern = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

/// Pure redirect function separated for deterministic unit testing of all
/// route-guard security rules.
String? evaluateRouteRedirect({
  required RouteGuardState guard,
  required String location,
}) {
  final isSplash = location == AppRoutes.splash;
  final isAuth = location == AppRoutes.auth;
  final isPolicy = location == AppRoutes.privacyPolicy ||
      location == AppRoutes.contentPolicy;

  // 1. Hold on splash until Firebase Auth + App Check + preferences initialize.
  if (!guard.isInitialized) {
    return isSplash ? null : AppRoutes.splash;
  }

  // 2. Require authenticated user + sanitized nickname for all gameplay routes.
  if (!guard.hasValidProfile) {
    if (isAuth || isPolicy) {
      return null;
    }
    return AppRoutes.auth;
  }

  // 3. Prevent returning to splash or onboarding auth once signed in.
  if (isSplash || isAuth) {
    return AppRoutes.home;
  }

  // 4. Redirect away from room entry screens once joined into an active room.
  if ((location == AppRoutes.createRoom || location == AppRoutes.joinRoom) &&
      guard.activeRoomId != null &&
      guard.activeRoomPhase != null &&
      !guard.isBlockedFromActiveRoom) {
    return AppRoutes.pathForRoomPhase(
      guard.activeRoomId!,
      guard.activeRoomPhase!,
    );
  }

  // 5. Guard all room-scoped routes against unjoined/blocked/out-of-phase deep links.
  if (location.startsWith('/room/')) {
    final segments = Uri.tryParse(location)?.pathSegments ?? const <String>[];
    if (segments.length < 3) {
      return AppRoutes.home;
    }
    final roomId = segments[1];
    if (!_validRoomIdPattern.hasMatch(roomId)) {
      return AppRoutes.home;
    }
    if (!guard.isMemberOfRoom(roomId) || guard.activeRoomPhase == null) {
      return AppRoutes.home;
    }

    final expectedPath = AppRoutes.pathForRoomPhase(
      roomId,
      guard.activeRoomPhase!,
    );
    if (location != expectedPath) {
      return expectedPath;
    }
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final guardNotifier = ref.watch(routeGuardProvider);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: guardNotifier,
    redirect: (BuildContext context, GoRouterState state) {
      return evaluateRouteRedirect(
        guard: guardNotifier.state,
        location: state.matchedLocation,
      );
    },
    errorBuilder: (BuildContext context, GoRouterState state) {
      if (state.error != null) {
        AppLogger.error('Router', state.error!);
      }
      return Scaffold(
        body: AppStatusStateView.error(
          context,
          message: state.error?.toString(),
          onRetry: () => context.go(AppRoutes.home),
        ),
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.auth,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.createRoom,
        builder: (context, state) => const CreateRoomScreen(),
      ),
      GoRoute(
        path: AppRoutes.joinRoom,
        builder: (context, state) => const JoinRoomScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacyPolicy,
        builder: (context, state) => const PolicyScreen(isPrivacy: true),
      ),
      GoRoute(
        path: AppRoutes.contentPolicy,
        builder: (context, state) => const PolicyScreen(isPrivacy: false),
      ),
      GoRoute(
        path: AppRoutes.lobbyPattern,
        builder: (context, state) => LobbyScreen(
          roomId: state.pathParameters['roomId'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.gamePattern,
        builder: (context, state) => GameScreen(
          roomId: state.pathParameters['roomId'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.votingPattern,
        builder: (context, state) => VotingScreen(
          roomId: state.pathParameters['roomId'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.roundResultsPattern,
        builder: (context, state) => RoundResultsScreen(
          roomId: state.pathParameters['roomId'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.finalResultsPattern,
        builder: (context, state) => FinalResultsScreen(
          roomId: state.pathParameters['roomId'] ?? '',
        ),
      ),
    ],
  );
});
