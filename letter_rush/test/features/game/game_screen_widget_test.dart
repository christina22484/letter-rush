import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letter_rush/core/l10n/app_localizations.dart';
import 'package:letter_rush/core/router/app_routes.dart';
import 'package:letter_rush/core/router/route_guard_state.dart';
import 'package:letter_rush/core/theme/app_theme.dart';
import 'package:letter_rush/features/game/application/game_controller.dart';
import 'package:letter_rush/features/game/domain/game_models.dart';
import 'package:letter_rush/features/game/presentation/game_screen.dart';
import 'package:letter_rush/features/lobby/application/room_controller.dart';
import 'package:letter_rush/features/lobby/domain/room_models.dart';

Widget _buildHarness({
  required Locale locale,
  required GameRoom room,
  required GameRound round,
  double width = 320,
  double textScale = 1.0,
}) {
  final guard = RouteGuardNotifier()
    ..setSignedInProfile(uid: 'u1', nickname: 'Host')
    ..setActiveRoom(roomId: room.id, phase: room.phase);

  return ProviderScope(
    overrides: [
      routeGuardProvider.overrideWith((ref) => guard),
      roomStreamProvider(room.id).overrideWith((ref) => Stream.value(room)),
      roundStreamProvider((roomId: room.id, roundNumber: room.currentRound))
          .overrideWith((ref) => Stream.value(round)),
    ],
    child: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 640),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(
        textDirection:
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: GameScreen(roomId: room.id),
        ),
      ),
    ),
  );
}

void main() {
  final activeRoom = const GameRoom(
    id: 'room_test_1234',
    code: 'K7M4PQ',
    hostUid: 'u1',
    phase: RoomPhase.playing,
    gameLanguage: GameLanguage.en,
    totalRounds: 5,
    includeHardLetters: false,
    currentRound: 1,
    playerCount: 2,
    blockedUids: [],
  );

  final activeRound = GameRound(
    roundNumber: 1,
    letter: 'F',
    phase: RoomPhase.playing,
    countdownStartAt: DateTime.now().subtract(const Duration(seconds: 10)),
    countdownEndAt: DateTime.now().subtract(const Duration(seconds: 7)),
    finishedCount: 1,
  );

  testWidgets('GameScreen renders letter, finish count, and 4 fields in LTR',
      (tester) async {
    await tester.pumpWidget(
      _buildHarness(
        locale: const Locale('en'),
        room: activeRoom,
        round: activeRound,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('F'), findsOneWidget);
    expect(find.text('1 player finished'), findsOneWidget);
    expect(find.text('Country'), findsOneWidget);
    expect(find.text('Animal'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Object'), findsOneWidget);
    expect(find.text('Finish!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GameScreen renders Arabic RTL at 320dp and 200% font scale without overflow',
      (tester) async {
    final arRoom = const GameRoom(
      id: 'room_test_ar12',
      code: 'K7M4PQ',
      hostUid: 'u1',
      phase: RoomPhase.playing,
      gameLanguage: GameLanguage.ar,
      totalRounds: 5,
      includeHardLetters: false,
      currentRound: 1,
      playerCount: 2,
      blockedUids: [],
    );

    final arRound = GameRound(
      roundNumber: 1,
      letter: 'م',
      phase: RoomPhase.playing,
      countdownStartAt: DateTime.now().subtract(const Duration(seconds: 10)),
      countdownEndAt: DateTime.now().subtract(const Duration(seconds: 7)),
      finishedCount: 0,
    );

    await tester.pumpWidget(
      _buildHarness(
        locale: const Locale('ar'),
        room: arRoom,
        round: arRound,
        width: 320,
        textScale: 2.0,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('م'), findsOneWidget);
    expect(find.text('بلاد'), findsOneWidget);
    expect(find.text('إنهاء!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
