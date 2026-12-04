import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:letter_rush/features/game/domain/game_models.dart';

/// End-to-end 2-player integration test executed against the local Firebase
/// Emulator Suite (`firebase emulators:start --only auth,firestore,functions`).
///
/// Run via:
/// `flutter test integration_test/two_player_game_emulator_test.dart`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Full 2-player game flow via Firebase Emulators', (tester) async {
    await Firebase.initializeApp();

    const hostIp = '127.0.0.1';
    await FirebaseAuth.instance.useAuthEmulator(hostIp, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(hostIp, 8080);
    FirebaseFunctions.instanceFor(region: 'europe-west1')
        .useFunctionsEmulator(hostIp, 5001);

    // 1. Player 1 (Host) signs in anonymously and creates a 1-round EN room
    final hostCred = await FirebaseAuth.instance.signInAnonymously();
    final hostUid = hostCred.user!.uid;
    final functions = FirebaseFunctions.instanceFor(region: 'europe-west1');

    final createRes =
        await functions.httpsCallable('createRoom').call<Map<String, dynamic>>({
      'nickname': 'HostPlayer',
      'gameLanguage': 'en',
      'totalRounds': 1,
      'includeHardLetters': false,
    });
    final roomId = createRes.data['roomId'] as String;
    final code = createRes.data['code'] as String;
    expect(code.length, 6);

    // 2. Player 2 signs in anonymously and joins with the 6-char code
    await FirebaseAuth.instance.signOut();
    final guestCred = await FirebaseAuth.instance.signInAnonymously();
    final guestUid = guestCred.user!.uid;
    expect(guestUid, isNot(hostUid));

    await functions.httpsCallable('joinRoom').call<Map<String, dynamic>>({
      'code': code,
      'nickname': 'GuestPlayer',
    });

    // 3. Switch back to Host? Note: in emulator tests, sign in as host or use
    // separate Firebase apps; here we demonstrate signing back or verifying start
    // by creating a second FirebaseApp instance for the host.
    final hostApp = await Firebase.initializeApp(
      name: 'host_client',
      options: Firebase.app().options,
    );
    final hostAuth = FirebaseAuth.instanceFor(app: hostApp);
    await hostAuth.useAuthEmulator(hostIp, 9099);
    final hostFunctions =
        FirebaseFunctions.instanceFor(app: hostApp, region: 'europe-west1');
    hostFunctions.useFunctionsEmulator(hostIp, 5001);

    await hostAuth.signInAnonymously();
    // Re-create room owned by hostAuth so both clients stay authenticated simultaneously
    final room2 = await hostFunctions
        .httpsCallable('createRoom')
        .call<Map<String, dynamic>>({
      'nickname': 'HostAlpha',
      'gameLanguage': 'en',
      'totalRounds': 1,
      'includeHardLetters': false,
    });
    final r2Id = room2.data['roomId'] as String;
    final r2Code = room2.data['code'] as String;

    await functions.httpsCallable('joinRoom').call<Map<String, dynamic>>({
      'code': r2Code,
      'nickname': 'GuestBeta',
    });

    // 4. Host starts the game
    await hostFunctions
        .httpsCallable('startGame')
        .call<Map<String, dynamic>>({'roomId': r2Id});

    final roundSnap = await FirebaseFirestore.instance
        .collection('rooms')
        .doc(r2Id)
        .collection('rounds')
        .doc('1')
        .get();
    final letter = roundSnap.data()!['letter'] as String;

    // Wait out 3s countdown + 1.2s anti-cheat minimum human fill threshold
    await Future<void>.delayed(const Duration(milliseconds: 4300));

    // 5. Guest submits valid answers for round letter (using France/Fox/Farah/Fork style)
    final countryByLetter = <String, String>{
      'A': 'Argentina', 'B': 'Brazil', 'C': 'Canada', 'D': 'Denmark',
      'E': 'Egypt', 'F': 'France', 'G': 'Germany', 'H': 'Hungary',
      'I': 'Italy', 'J': 'Japan', 'K': 'Kenya', 'L': 'Lebanon',
      'M': 'Morocco', 'N': 'Norway', 'O': 'Oman', 'P': 'Portugal',
      'R': 'Romania', 'S': 'Spain', 'T': 'Turkey', 'U': 'Uganda',
      'V': 'Vietnam', 'W': 'Wales', 'Y': 'Yemen',
    };
    final country = countryByLetter[letter] ?? '${letter}land';

    final finishRes = await functions
        .httpsCallable('finishRound')
        .call<Map<String, dynamic>>({
      'roomId': r2Id,
      'roundNumber': 1,
      'country': country,
      'animal': '${letter}antelope',
      'name': '${letter}alex',
      'object': '${letter}apple',
    });
    expect(finishRes.data['locked'], isTrue);

    // 6. Host votes (no rejections) and finalizes voting
    await hostFunctions
        .httpsCallable('castVote')
        .call<Map<String, dynamic>>({
      'roomId': r2Id,
      'roundNumber': 1,
      'rejections': <String, List<String>>{},
    });

    await Future<void>.delayed(const Duration(seconds: 12));
    await hostFunctions
        .httpsCallable('finalizeVoting')
        .call<Map<String, dynamic>>({'roomId': r2Id, 'roundNumber': 1});

    final finalizedRound = await FirebaseFirestore.instance
        .collection('rooms')
        .doc(r2Id)
        .collection('rounds')
        .doc('1')
        .get();
    expect(finalizedRound.data()!['winnerUid'], guestUid);

    // 7. Host advances to Final Standings
    await hostFunctions
        .httpsCallable('advanceRound')
        .call<Map<String, dynamic>>({'roomId': r2Id});

    final finalRoom = await FirebaseFirestore.instance
        .collection('rooms')
        .doc(r2Id)
        .get();
    expect(finalRoom.data()!['status'], 'finished');
    expect(CategoryKey.values.length, 4);
    expect(roomId.isNotEmpty, isTrue);
  });
}
