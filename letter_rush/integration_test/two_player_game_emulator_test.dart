import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:letter_rush/core/utils/country_catalog.dart';
import 'package:letter_rush/features/game/data/firebase_game_repository.dart';
import 'package:letter_rush/features/game/domain/game_models.dart';
import 'package:letter_rush/features/lobby/data/firebase_room_repository.dart';
import 'package:letter_rush/features/lobby/domain/room_models.dart';

/// End-to-end 2-player integration test executed against the local Firebase
/// Emulator Suite (`firebase emulators:start --only auth,firestore`).
///
/// Run via:
/// `flutter test integration_test/two_player_game_emulator_test.dart`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Full 2-player game flow via Firebase Emulators', (tester) async {
    await Firebase.initializeApp();

    const databaseId =
        'ai-studio-android-letterru-a94035bd-2309-4256-ba9c-5ec9a8b2ea6c';
    const hostIp = '127.0.0.1';
    await FirebaseAuth.instance.useAuthEmulator(hostIp, 9099);
    final guestFirestore = FirebaseFirestore.instanceFor(
      app: Firebase.app(),
      databaseId: databaseId,
    );
    guestFirestore.useFirestoreEmulator(hostIp, 8080);

    final guestCred = await FirebaseAuth.instance.signInAnonymously();
    final guestUid = guestCred.user!.uid;

    final hostApp = await Firebase.initializeApp(
      name: 'host_client',
      options: Firebase.app().options,
    );
    final hostAuth = FirebaseAuth.instanceFor(app: hostApp);
    await hostAuth.useAuthEmulator(hostIp, 9099);
    final hostFirestore = FirebaseFirestore.instanceFor(
      app: hostApp,
      databaseId: databaseId,
    );
    hostFirestore.useFirestoreEmulator(hostIp, 8080);

    final hostCred = await hostAuth.signInAnonymously();
    expect(guestUid, isNot(hostCred.user!.uid));

    final catalog = CountryCatalog();
    await catalog.ensureLoaded();

    final hostRooms = FirebaseRoomRepository(
      firestore: hostFirestore,
      auth: hostAuth,
    );
    final guestRooms = FirebaseRoomRepository();
    final hostGames = FirebaseGameRepository(
      firestore: hostFirestore,
      auth: hostAuth,
      countryCatalog: catalog,
    );
    final guestGames = FirebaseGameRepository(countryCatalog: catalog);

    final created = await hostRooms.createRoom(
      nickname: 'HostAlpha',
      gameLanguage: GameLanguage.en,
      totalRounds: 1,
      includeHardLetters: false,
    );
    expect(created.code.length, 6);

    final joinedRoomId = await guestRooms.joinRoom(
      code: created.code,
      nickname: 'GuestBeta',
    );
    expect(joinedRoomId, created.roomId);

    await hostRooms.startGame(created.roomId);

    final roundSnap = await guestFirestore
        .collection('rooms')
        .doc(created.roomId)
        .collection('rounds')
        .doc('1')
        .get();
    final letter = roundSnap.data()!['letter'] as String;

    const countryByLetter = <String, String>{
      'A': 'Argentina', 'B': 'Brazil', 'C': 'Canada', 'D': 'Denmark',
      'E': 'Egypt', 'F': 'France', 'G': 'Germany', 'H': 'Hungary',
      'I': 'Italy', 'J': 'Japan', 'K': 'Kenya', 'L': 'Lebanon',
      'M': 'Morocco', 'N': 'Norway', 'O': 'Oman', 'P': 'Portugal',
      'R': 'Romania', 'S': 'Spain', 'T': 'Turkey', 'U': 'Uganda',
      'V': 'Vietnam', 'W': 'Wales', 'Y': 'Yemen',
    };
    final country = countryByLetter[letter] ?? '${letter}land';

    final finishOutcome = await guestGames.finishRound(
      roomId: created.roomId,
      roundNumber: 1,
      country: country,
      animal: '${letter}antelope',
      name: '${letter}alex',
      object: '${letter}apple',
    );
    expect(finishOutcome.locked, isTrue);

    await hostGames.castVote(
      roomId: created.roomId,
      roundNumber: 1,
      rejections: const <String, Set<VotableCategory>>{},
    );
    await guestGames.castVote(
      roomId: created.roomId,
      roundNumber: 1,
      rejections: const <String, Set<VotableCategory>>{},
    );

    await hostGames.finalizeVoting(roomId: created.roomId, roundNumber: 1);

    final finalizedRound = await guestFirestore
        .collection('rooms')
        .doc(created.roomId)
        .collection('rounds')
        .doc('1')
        .get();
    expect(finalizedRound.data()!['winnerUid'], guestUid);

    await hostGames.advanceRound(created.roomId);

    final finalRoom = await guestFirestore
        .collection('rooms')
        .doc(created.roomId)
        .get();
    expect(finalRoom.data()!['status'], 'finished');
    expect(CategoryKey.values.length, 4);
  });
}
