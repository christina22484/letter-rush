import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, before, beforeEach, describe, it } from "node:test";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import { doc, getDoc, getDocs, collection, serverTimestamp, setDoc, Timestamp, updateDoc } from "firebase/firestore";

let testEnv: RulesTestEnvironment;

const ROOM_ID = "room_test_123456";

describe("Firestore Security Rules", () => {
  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: "letter-rush-rules-test",
      firestore: {
        rules: readFileSync("../firestore.rules", "utf8"),
      },
    });
  });

  after(async () => {
    await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "roomCodes", "K7M4PQ"), { roomId: ROOM_ID });
      await setDoc(doc(db, "rooms", ROOM_ID), {
        code: "K7M4PQ",
        hostUid: "alice",
        status: "playing",
        blockedUids: ["blocked_user"],
      });
      await setDoc(doc(db, "rooms", ROOM_ID, "players", "alice"), {
        uid: "alice",
        nickname: "Alice",
        isHost: true,
        connectionState: "connected",
        score: 0,
      });
      await setDoc(doc(db, "rooms", ROOM_ID, "players", "bob"), {
        uid: "bob",
        nickname: "Bob",
        isHost: false,
        connectionState: "connected",
        score: 0,
      });
      await setDoc(doc(db, "rooms", ROOM_ID, "rounds", "1"), {
        roundNumber: 1,
        letter: "E",
        status: "playing",
        countdownEndAt: Timestamp.fromMillis(Date.now() - 5000),
        lockedAt: null,
      });
      await setDoc(doc(db, "rooms", ROOM_ID, "rounds", "1", "submissions", "alice"), {
        uid: "alice",
        country: "Egypt",
        animal: "Elephant",
        name: "Elena",
        object: "Envelope",
        autoValid: false,
        isWinner: false,
        finishOrder: 0,
      });
    });
  });

  it("blocks unauthenticated reads and room listing", async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anonDb, "rooms", ROOM_ID)));

    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(getDocs(collection(aliceDb, "rooms")));
    await assertFails(getDoc(doc(aliceDb, "roomCodes", "K7M4PQ")));
  });

  it("allows joined members to read room and blocks outsiders and blocked users", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertSucceeds(getDoc(doc(aliceDb, "rooms", ROOM_ID)));

    const outsiderDb = testEnv.authenticatedContext("eve").firestore();
    await assertFails(getDoc(doc(outsiderDb, "rooms", ROOM_ID)));

    const blockedDb = testEnv.authenticatedContext("blocked_user").firestore();
    await assertFails(getDoc(doc(blockedDb, "rooms", ROOM_ID)));
  });

  it("prevents clients from mutating rooms, players, rounds, or votes directly", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      updateDoc(doc(aliceDb, "rooms", ROOM_ID), { status: "finished" })
    );
    await assertFails(
      updateDoc(doc(aliceDb, "rooms", ROOM_ID, "players", "alice"), { score: 99 })
    );
    await assertFails(
      updateDoc(doc(aliceDb, "rooms", ROOM_ID, "rounds", "1"), { letter: "A" })
    );
    await assertFails(
      setDoc(doc(aliceDb, "rooms", ROOM_ID, "rounds", "1", "votes", "alice"), {
        voterUid: "alice",
        rejections: {},
      })
    );
  });

  it("prevents reading another player's answers while round is playing, allows after locked", async () => {
    const bobDb = testEnv.authenticatedContext("bob").firestore();
    await assertFails(
      getDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "alice"))
    );

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), "rooms", ROOM_ID, "rounds", "1"), {
        status: "locked",
        lockedAt: Timestamp.now(),
      });
    });

    await assertSucceeds(
      getDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "alice"))
    );
  });

  it("allows own draft write after countdown, rejects pre-countdown, other UID, forged winner, and post-lock writes", async () => {
    const bobDb = testEnv.authenticatedContext("bob").firestore();

    // Valid own draft write during playing
    await assertSucceeds(
      setDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "bob"), {
        uid: "bob",
        country: "Ecuador",
        animal: "Eagle",
        name: "Ethan",
        object: "Eraser",
        updatedAt: serverTimestamp(),
        autoValid: false,
        isWinner: false,
        finishOrder: 0,
      })
    );

    // Reject forging isWinner=true
    await assertFails(
      setDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "bob"), {
        uid: "bob",
        country: "Ecuador",
        animal: "Eagle",
        name: "Ethan",
        object: "Eraser",
        updatedAt: serverTimestamp(),
        autoValid: true,
        isWinner: true,
        finishOrder: 1,
      })
    );

    // Reject writing Alice's submission
    await assertFails(
      setDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "alice"), {
        uid: "alice",
        country: "X",
        animal: "X",
        name: "X",
        object: "X",
        updatedAt: serverTimestamp(),
        autoValid: false,
        isWinner: false,
        finishOrder: 0,
      })
    );

    // Reject writing before countdownEndAt
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), "rooms", ROOM_ID, "rounds", "1"), {
        status: "countdown",
        countdownEndAt: Timestamp.fromMillis(Date.now() + 60000),
      });
    });

    await assertFails(
      setDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "bob"), {
        uid: "bob",
        country: "Estonia",
        animal: "Eel",
        name: "Emma",
        object: "Engine",
        updatedAt: serverTimestamp(),
        autoValid: false,
        isWinner: false,
        finishOrder: 0,
      })
    );

    // Lock the round -> reject further writes
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), "rooms", ROOM_ID, "rounds", "1"), {
        status: "voting",
        countdownEndAt: Timestamp.fromMillis(Date.now() - 5000),
        lockedAt: Timestamp.now(),
      });
    });

    await assertFails(
      setDoc(doc(bobDb, "rooms", ROOM_ID, "rounds", "1", "submissions", "bob"), {
        uid: "bob",
        country: "Estonia",
        animal: "Eel",
        name: "Emma",
        object: "Engine",
        updatedAt: serverTimestamp(),
        autoValid: false,
        isWinner: false,
        finishOrder: 0,
      })
    );
  });
});
