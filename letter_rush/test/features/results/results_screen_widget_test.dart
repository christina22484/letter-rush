import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letter_rush/core/l10n/app_localizations.dart';
import 'package:letter_rush/core/router/app_routes.dart';
import 'package:letter_rush/core/router/route_guard_state.dart';
import 'package:letter_rush/core/theme/app_theme.dart';
import 'package:letter_rush/features/game/application/game_controller.dart';
import 'package:letter_rush/features/game/domain/game_models.dart';
import 'package:letter_rush/features/lobby/application/room_controller.dart';
import 'package:letter_rush/features/lobby/domain/room_models.dart';
import 'package:letter_rush/features/results/presentation/final_results_screen.dart';
import 'package:letter_rush/features/results/presentation/round_results_screen.dart';

void main() {
  const roomId = 'room_res_12345';
  final players = [
    RoomPlayer(
      uid: 'u1',
      nickname: 'Alice',
      isHost: true,
      connectionState: PlayerConnectionState.connected,
      score: 2,
      joinedAt: DateTime(2026),
    ),
    RoomPlayer(
      uid: 'u2',
      nickname: 'Bob',
      isHost: false,
      connectionState: PlayerConnectionState.connected,
      score: 1,
      joinedAt: DateTime(2026, 1, 2),
    ),
  ];

  final round = GameRound(
    roundNumber: 1,
    letter: 'F',
    phase: RoomPhase.results,
    countdownStartAt: DateTime(2026),
    countdownEndAt: DateTime(2026),
    finishedCount: 2,
    winnerUid: 'u1',
  );

  final submissions = [
    const RoundSubmission(
      uid: 'u1',
      country: 'France',
      animal: 'Fox',
      name: 'Farah',
      object: 'Fork',
      finishOrder: 1,
      autoValid: true,
      fieldStatus: {
        CategoryKey.country: FieldValidationStatus.valid,
        CategoryKey.animal: FieldValidationStatus.valid,
        CategoryKey.name: FieldValidationStatus.valid,
        CategoryKey.object: FieldValidationStatus.valid,
      },
      isWinner: true,
    ),
  ];

  Widget wrapScreen({
    required Locale locale,
    required GameRoom room,
    required Widget child,
  }) {
    final guard = RouteGuardNotifier()
      ..setSignedInProfile(uid: 'u1', nickname: 'Alice')
      ..setActiveRoom(roomId: room.id, phase: room.phase);

    return ProviderScope(
      overrides: [
        routeGuardProvider.overrideWith((ref) => guard),
        roomStreamProvider(room.id).overrideWith((ref) => Stream.value(room)),
        playersStreamProvider(room.id)
            .overrideWith((ref) => Stream.value(players)),
        roundStreamProvider((roomId: room.id, roundNumber: room.currentRound))
            .overrideWith((ref) => Stream.value(round)),
        submissionsStreamProvider(
                (roomId: room.id, roundNumber: room.currentRound))
            .overrideWith((ref) => Stream.value(submissions)),
      ],
      child: Directionality(
        textDirection:
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: child,
        ),
      ),
    );
  }

  testWidgets('RoundResultsScreen displays winner and Next Round in LTR',
      (tester) async {
    const room = GameRoom(
      id: roomId,
      code: 'K7M4PQ',
      hostUid: 'u1',
      phase: RoomPhase.results,
      gameLanguage: GameLanguage.en,
      totalRounds: 5,
      includeHardLetters: false,
      currentRound: 1,
      playerCount: 2,
      blockedUids: [],
    );

    await tester.pumpWidget(
      wrapScreen(
        locale: const Locale('en'),
        room: room,
        child: const RoundResultsScreen(roomId: roomId),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Alice won this round!'), findsOneWidget);
    expect(find.text('Next Round'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FinalResultsScreen renders Arabic RTL champion and actions',
      (tester) async {
    const finishedRoom = GameRoom(
      id: roomId,
      code: 'K7M4PQ',
      hostUid: 'u1',
      phase: RoomPhase.finished,
      gameLanguage: GameLanguage.ar,
      totalRounds: 5,
      includeHardLetters: false,
      currentRound: 5,
      playerCount: 2,
      blockedUids: [],
      endReason: RoomEndReason.completed,
    );

    await tester.pumpWidget(
      wrapScreen(
        locale: const Locale('ar'),
        room: finishedRoom,
        child: const FinalResultsScreen(roomId: roomId),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('النتائج النهائية'), findsOneWidget);
    expect(find.text('البطل: Alice'), findsOneWidget);
    expect(find.text('العب مجددًا'), findsOneWidget);
    expect(find.text('مغادرة الغرفة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
