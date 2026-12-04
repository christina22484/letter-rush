const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { test, before, after, beforeEach } = require("node:test");
const fs = require("node:fs");

let testEnv;
const PROJECT_ID = process.env.GCP_PROJECT || "demo-no-project";
const ALICE_UID = "alice_host_123";
const BOB_UID = "bob_player_456";
const CHARLIE_UID = "charlie_outsider_789";

const [emulatorHost, emulatorPortStr] = (
  process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8085"
).split(":");
const emulatorPort = parseInt(emulatorPortStr, 10);

before(async () => {
  const rules = fs.readFileSync("./firestore.rules", "utf8");
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      rules,
      host: emulatorHost,
      port: emulatorPort,
    },
  });
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

beforeEach(async () => {
  if (testEnv) {
    await testEnv.clearFirestore();
  }
});

function pastTime(msAgo = 2000) {
  return new Date(Date.now() - msAgo);
}

test("Unauthenticated user: denied across all collections", async () => {
  const unauthDb = testEnv.unauthenticatedContext().firestore();
  await assertFails(unauthDb.collection("users").doc(ALICE_UID).get());
  await assertFails(unauthDb.collection("roomCodes").doc("ABC234").get());
  await assertFails(unauthDb.collection("rooms").doc("room_1").get());
  await assertFails(unauthDb.collection("rooms").get());
  await assertFails(unauthDb.collection("reports").get());
  await assertFails(
    unauthDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      nickname: "Anon",
      preferredUiLocale: "en",
      ageConfirmed: true,
      createdAt: pastTime(),
      updatedAt: pastTime(),
    })
  );
});

test("Users collection: owner CRUD succeeds, cross-user read/write & future timestamp fail", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const bobDb = testEnv.authenticatedContext(BOB_UID).firestore();
  const now = pastTime(5000);

  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).set({
      userId: ALICE_UID,
      nickname: "Alice",
      preferredUiLocale: "en",
      ageConfirmed: true,
      createdAt: now,
      updatedAt: now,
    })
  );

  // Partial update allowed fields
  await assertSucceeds(
    aliceDb.collection("users").doc(ALICE_UID).update({
      nickname: "AliceAR",
      preferredUiLocale: "ar",
      updatedAt: pastTime(1000),
    })
  );

  // Reject ghost field / shadow update
  await assertFails(
    aliceDb.collection("users").doc(ALICE_UID).update({
      isAdmin: true,
      updatedAt: pastTime(500),
    })
  );

  // Reject future timestamp
  await assertFails(
    aliceDb.collection("users").doc(ALICE_UID).update({
      nickname: "TimeTraveler",
      updatedAt: new Date(Date.now() + 60000),
    })
  );

  // Reject cross-user read/write/delete
  await assertFails(bobDb.collection("users").doc(ALICE_UID).get());
  await assertFails(
    bobDb.collection("users").doc(ALICE_UID).update({
      nickname: "Hijack",
      updatedAt: pastTime(500),
    })
  );
  await assertFails(bobDb.collection("users").doc(ALICE_UID).delete());

  // Owner delete allowed (Settings -> Delete My Data)
  await assertSucceeds(aliceDb.collection("users").doc(ALICE_UID).delete());
});

test("Room creation batch, roomCodes anti-enumeration, and player join", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const bobDb = testEnv.authenticatedContext(BOB_UID).firestore();
  const created = pastTime(10000);

  // Room creation batch mirrors RoomRepository.createRoom()
  const batch = aliceDb.batch();
  batch.set(aliceDb.collection("rooms").doc("room_1"), {
    code: "AB23CD",
    hostUid: ALICE_UID,
    status: "lobby",
    gameLanguage: "en",
    totalRounds: 5,
    includeHardLetters: false,
    currentRound: 0,
    usedLetters: [],
    playerCount: 1,
    memberUids: [ALICE_UID],
    blockedUids: [],
    endReason: "",
    createdAt: created,
    updatedAt: created,
  });
  batch.set(aliceDb.collection("roomCodes").doc("AB23CD"), {
    code: "AB23CD",
    roomId: "room_1",
    hostUid: ALICE_UID,
    createdAt: created,
    updatedAt: created,
  });
  batch.set(
    aliceDb.collection("rooms").doc("room_1").collection("players").doc(ALICE_UID),
    {
      uid: ALICE_UID,
      nickname: "Alice",
      hostFlag: true,
      connectionState: "online",
      score: 0,
      lastScoredRound: 0,
      memberUids: [ALICE_UID],
      joinedAt: created,
      lastSeenAt: created,
      updatedAt: created,
    }
  );
  await assertSucceeds(batch.commit());

  // roomCodes: single get succeeds, list is strictly forbidden
  await assertSucceeds(bobDb.collection("roomCodes").doc("AB23CD").get());
  await assertFails(bobDb.collection("roomCodes").get());

  // rooms: filtered query succeeds, unfiltered list fails
  await assertSucceeds(
    aliceDb.collection("rooms").where("memberUids", "array-contains", ALICE_UID).get()
  );
  await assertFails(aliceDb.collection("rooms").get());

  // Bob joins room atomically via batch (mirrors RoomRepository.joinRoom())
  const joinTime = pastTime(3000);
  const joinBatch = bobDb.batch();
  joinBatch.update(bobDb.collection("rooms").doc("room_1"), {
    memberUids: [ALICE_UID, BOB_UID],
    playerCount: 2,
    updatedAt: joinTime,
  });
  joinBatch.set(
    bobDb.collection("rooms").doc("room_1").collection("players").doc(BOB_UID),
    {
      uid: BOB_UID,
      nickname: "Bob",
      hostFlag: false,
      connectionState: "online",
      score: 0,
      lastScoredRound: 0,
      memberUids: [ALICE_UID, BOB_UID],
      joinedAt: joinTime,
      lastSeenAt: joinTime,
      updatedAt: joinTime,
    }
  );
  joinBatch.update(
    bobDb.collection("rooms").doc("room_1").collection("players").doc(ALICE_UID),
    {
      memberUids: [ALICE_UID, BOB_UID],
      hostFlag: true,
      updatedAt: joinTime,
    }
  );
  await assertSucceeds(joinBatch.commit());

  // Bob cannot escalate himself to hostFlag = true
  await assertFails(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("players")
      .doc(BOB_UID)
      .update({
        hostFlag: true,
        updatedAt: pastTime(500),
      })
  );

  // Scoped players query succeeds; unfiltered query fails
  await assertSucceeds(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("players")
      .where("memberUids", "array-contains", BOB_UID)
      .get()
  );
  await assertFails(
    bobDb.collection("rooms").doc("room_1").collection("players").get()
  );
});

test("Round lifecycle, anti-peek submissions, voting, and terminal state lock", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const bobDb = testEnv.authenticatedContext(BOB_UID).firestore();
  const charlieDb = testEnv.authenticatedContext(CHARLIE_UID).firestore();
  const t0 = pastTime(15000);

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await db.collection("rooms").doc("room_1").set({
      code: "XY45ZW",
      hostUid: ALICE_UID,
      status: "playing",
      gameLanguage: "en",
      totalRounds: 5,
      includeHardLetters: false,
      currentRound: 1,
      usedLetters: ["B"],
      playerCount: 2,
      memberUids: [ALICE_UID, BOB_UID],
      blockedUids: [],
      endReason: "",
      createdAt: t0,
      updatedAt: t0,
    });
    await db.collection("rooms").doc("room_1").collection("players").doc(ALICE_UID).set({
      uid: ALICE_UID,
      nickname: "Alice",
      hostFlag: true,
      connectionState: "online",
      score: 0,
      lastScoredRound: 0,
      memberUids: [ALICE_UID, BOB_UID],
      joinedAt: t0,
      lastSeenAt: t0,
      updatedAt: t0,
    });
    await db.collection("rooms").doc("room_1").collection("players").doc(BOB_UID).set({
      uid: BOB_UID,
      nickname: "Bob",
      hostFlag: false,
      connectionState: "online",
      score: 0,
      lastScoredRound: 0,
      memberUids: [ALICE_UID, BOB_UID],
      joinedAt: t0,
      lastSeenAt: t0,
      updatedAt: t0,
    });
  });

  // Host creates Round 1
  const t1 = pastTime(8000);
  await assertSucceeds(
    aliceDb.collection("rooms").doc("room_1").collection("rounds").doc("round_1").set({
      roundNumber: 1,
      letter: "B",
      status: "active",
      countdownSeconds: 3,
      votingSeconds: 10,
      finishedCount: 0,
      resolutionReason: "",
      memberUids: [ALICE_UID, BOB_UID],
      startedAt: t1,
      createdAt: t1,
      updatedAt: t1,
    })
  );

  // Non-host Bob cannot create a round
  await assertFails(
    bobDb.collection("rooms").doc("room_1").collection("rounds").doc("round_2").set({
      roundNumber: 2,
      letter: "C",
      status: "active",
      countdownSeconds: 3,
      votingSeconds: 10,
      finishedCount: 0,
      resolutionReason: "",
      memberUids: [ALICE_UID, BOB_UID],
      startedAt: t1,
      createdAt: t1,
      updatedAt: t1,
    })
  );

  // Alice creates her draft submission (revealed = false)
  await assertSucceeds(
    aliceDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .doc(ALICE_UID)
      .set({
        uid: ALICE_UID,
        country: "Brazil",
        animal: "Bear",
        personName: "Bella",
        objectItem: "Book",
        finishOrder: 0,
        autoValid: true,
        countryValid: true,
        revealed: false,
        memberUids: [ALICE_UID, BOB_UID],
        submittedAt: t1,
        createdAt: t1,
        updatedAt: t1,
      })
  );

  // Anti-peek: Bob CANNOT get Alice's unrevealed submission or list unrevealed submissions
  await assertFails(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .doc(ALICE_UID)
      .get()
  );
  await assertFails(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .where("memberUids", "array-contains", BOB_UID)
      .get()
  );

  // Bob CAN list his own submission even when unrevealed == false
  await assertSucceeds(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .where("memberUids", "array-contains", BOB_UID)
      .where("uid", "==", BOB_UID)
      .get()
  );

  // Alice finishes round -> locks round & reveals her submission
  const t2 = pastTime(4000);
  await assertSucceeds(
    aliceDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .update({
        status: "locked",
        finishedCount: 1,
        firstFinisherUid: ALICE_UID,
        lockedAt: t2,
        updatedAt: t2,
      })
  );
  await assertSucceeds(
    aliceDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .doc(ALICE_UID)
      .update({
        finishOrder: 1,
        revealed: true,
        submittedAt: t2,
        updatedAt: t2,
      })
  );

  // Now revealed == true: Bob CAN list revealed submissions!
  await assertSucceeds(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .where("memberUids", "array-contains", BOB_UID)
      .where("revealed", "==", true)
      .get()
  );

  // Outsider Charlie denied on unfiltered/other-member queries and direct doc read
  await assertFails(
    charlieDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .where("revealed", "==", true)
      .get()
  );
  await assertFails(
    charlieDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("submissions")
      .doc(ALICE_UID)
      .get()
  );

  // Transition to voting -> Bob casts a vote
  const t3 = pastTime(2000);
  await assertSucceeds(
    aliceDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .update({
        status: "voting",
        votingStartedAt: t3,
        updatedAt: t3,
      })
  );

  await assertSucceeds(
    bobDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .collection("votes")
      .doc(BOB_UID)
      .set({
        voterUid: BOB_UID,
        rejectedKeys: [],
        memberUids: [ALICE_UID, BOB_UID],
        createdAt: t3,
        updatedAt: t3,
      })
  );

  // Resolve round -> results + score +1 (atomic batch)
  const t4 = pastTime(1000);
  const resBatch = aliceDb.batch();
  resBatch.update(
    aliceDb.collection("rooms").doc("room_1").collection("rounds").doc("round_1"),
    {
      status: "results",
      winnerUid: ALICE_UID,
      resolutionReason: "first_finisher",
      updatedAt: t4,
    }
  );
  resBatch.update(
    aliceDb.collection("rooms").doc("room_1").collection("players").doc(ALICE_UID),
    {
      score: 1,
      lastScoredRound: 1,
      updatedAt: t4,
    }
  );
  await assertSucceeds(resBatch.commit());

  // Terminal state lock: round in "results" cannot be modified again
  await assertFails(
    aliceDb
      .collection("rooms")
      .doc("room_1")
      .collection("rounds")
      .doc("round_1")
      .update({
        status: "voting",
        updatedAt: pastTime(200),
      })
  );

  // Room terminal state lock
  await assertSucceeds(
    aliceDb.collection("rooms").doc("room_1").update({
      status: "finished",
      endReason: "completed",
      updatedAt: pastTime(150),
    })
  );
  await assertFails(
    aliceDb.collection("rooms").doc("room_1").update({
      status: "lobby",
      updatedAt: pastTime(50),
    })
  );
});

test("Moderation reports: reporter create & read own, cannot report self or read others", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const bobDb = testEnv.authenticatedContext(BOB_UID).firestore();
  const t0 = pastTime(1000);

  await assertSucceeds(
    aliceDb.collection("reports").doc("rep_1").set({
      reporterUid: ALICE_UID,
      reportedUid: BOB_UID,
      roomId: "room_1",
      roundNumber: 1,
      reason: "Inappropriate answer",
      contentExcerpt: "bad word",
      createdAt: t0,
    })
  );

  // Cannot report self
  await assertFails(
    aliceDb.collection("reports").doc("rep_self").set({
      reporterUid: ALICE_UID,
      reportedUid: ALICE_UID,
      roomId: "room_1",
      roundNumber: 1,
      reason: "Self report",
      contentExcerpt: "test",
      createdAt: t0,
    })
  );

  // Bob cannot read Alice's report
  await assertFails(bobDb.collection("reports").doc("rep_1").get());
  await assertFails(bobDb.collection("reports").get());
});

test("Solo preview flow: createRoom -> startNextRound -> finishRound -> voting -> results -> leaveRoom", async () => {
  const aliceDb = testEnv.authenticatedContext(ALICE_UID).firestore();
  const charlieDb = testEnv.authenticatedContext(CHARLIE_UID).firestore();
  const created = pastTime(8000);

  // 1. Create room (mirrors RoomRepository.createRoom)
  const createBatch = aliceDb.batch();
  createBatch.set(aliceDb.collection("rooms").doc("solo_room"), {
    code: "SL23PR",
    hostUid: ALICE_UID,
    status: "lobby",
    gameLanguage: "en",
    totalRounds: 5,
    includeHardLetters: false,
    currentRound: 0,
    usedLetters: [],
    playerCount: 1,
    memberUids: [ALICE_UID],
    blockedUids: [],
    endReason: "",
    createdAt: created,
    updatedAt: created,
  });
  createBatch.set(aliceDb.collection("roomCodes").doc("SL23PR"), {
    code: "SL23PR",
    roomId: "solo_room",
    hostUid: ALICE_UID,
    createdAt: created,
    updatedAt: created,
  });
  createBatch.set(
    aliceDb.collection("rooms").doc("solo_room").collection("players").doc(ALICE_UID),
    {
      uid: ALICE_UID,
      nickname: "Alice",
      hostFlag: true,
      connectionState: "online",
      score: 0,
      lastScoredRound: 0,
      memberUids: [ALICE_UID],
      joinedAt: created,
      lastSeenAt: created,
      updatedAt: created,
    }
  );
  await assertSucceeds(createBatch.commit());

  // Outsider Charlie cannot probe non-existent rounds
  await assertFails(
    charlieDb.collection("rooms").doc("solo_room").collection("rounds").doc("round_1").get()
  );

  // 2. startNextRound in transaction (mirrors GameRepository.startNextRound)
  const t1 = pastTime(5000);
  await assertSucceeds(
    aliceDb.runTransaction(async (tx) => {
      const roomRef = aliceDb.collection("rooms").doc("solo_room");
      const roomSnap = await tx.get(roomRef);
      const roundRef = roomRef.collection("rounds").doc("round_1");
      await tx.get(roundRef);
      tx.update(roomRef, {
        status: "playing",
        currentRound: 1,
        usedLetters: ["M"],
        updatedAt: t1,
      });
      tx.set(roundRef, {
        roundNumber: 1,
        letter: "M",
        status: "active",
        countdownSeconds: 3,
        votingSeconds: 10,
        finishedCount: 0,
        resolutionReason: "",
        memberUids: roomSnap.data().memberUids,
        startedAt: t1,
        createdAt: t1,
        updatedAt: t1,
      });
    })
  );

  // 3. finishRound in transaction when submission does not exist yet (mirrors GameRepository.finishRound)
  const t2 = pastTime(3500);
  await assertSucceeds(
    aliceDb.runTransaction(async (tx) => {
      const roundRef = aliceDb.collection("rooms").doc("solo_room").collection("rounds").doc("round_1");
      await tx.get(roundRef);
      const subRef = roundRef.collection("submissions").doc(ALICE_UID);
      await tx.get(subRef);
      tx.update(roundRef, {
        status: "locked",
        finishedCount: 1,
        firstFinisherUid: ALICE_UID,
        lockedAt: t2,
        updatedAt: t2,
      });
      tx.set(subRef, {
        uid: ALICE_UID,
        country: "Mexico",
        animal: "Monkey",
        personName: "Maya",
        objectItem: "Mirror",
        finishOrder: 1,
        autoValid: true,
        countryValid: true,
        revealed: true,
        memberUids: [ALICE_UID],
        submittedAt: t2,
        createdAt: t2,
        updatedAt: t2,
      });
    })
  );

  // 4. Transition to voting + fresh vote write in transaction (mirrors startVoting + submitVotes)
  const t3 = pastTime(2000);
  await assertSucceeds(
    aliceDb.collection("rooms").doc("solo_room").collection("rounds").doc("round_1").update({
      status: "voting",
      votingStartedAt: t3,
      updatedAt: t3,
    })
  );
  await assertSucceeds(
    aliceDb.runTransaction(async (tx) => {
      const roundRef = aliceDb.collection("rooms").doc("solo_room").collection("rounds").doc("round_1");
      await tx.get(roundRef);
      const voteRef = roundRef.collection("votes").doc(ALICE_UID);
      await tx.get(voteRef);
      tx.set(voteRef, {
        voterUid: ALICE_UID,
        rejectedKeys: [],
        memberUids: [ALICE_UID],
        createdAt: t3,
        updatedAt: t3,
      });
    })
  );

  // 5. resolveRoundResults (mirrors GameRepository.resolveRoundResults)
  const t4 = pastTime(1000);
  await assertSucceeds(
    aliceDb.runTransaction(async (tx) => {
      const roomRef = aliceDb.collection("rooms").doc("solo_room");
      const roundRef = roomRef.collection("rounds").doc("round_1");
      const playerRef = roomRef.collection("players").doc(ALICE_UID);
      await tx.get(roundRef);
      await tx.get(playerRef);
      tx.update(roundRef, {
        status: "results",
        winnerUid: ALICE_UID,
        resolutionReason: "first_finisher",
        updatedAt: t4,
      });
      tx.update(playerRef, {
        score: 1,
        lastScoredRound: 1,
        updatedAt: t4,
      });
    })
  );

  // 6. leaveRoom in transaction (mirrors RoomRepository.leaveRoom when solo playing)
  const t5 = pastTime(500);
  await assertSucceeds(
    aliceDb.runTransaction(async (tx) => {
      const roomRef = aliceDb.collection("rooms").doc("solo_room");
      await tx.get(roomRef);
      const pRef = roomRef.collection("players").doc(ALICE_UID);
      await tx.get(pRef);
      const cRef = aliceDb.collection("roomCodes").doc("SL23PR");
      await tx.get(cRef);
      tx.update(roomRef, {
        memberUids: [],
        playerCount: 0,
        hostUid: ALICE_UID,
        status: "finished",
        endReason: "insufficient_players",
        updatedAt: t5,
      });
      tx.delete(cRef);
      tx.delete(pRef);
    })
  );
});

