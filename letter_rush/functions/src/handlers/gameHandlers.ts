import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { pickNextLetter } from "../domain/letters.js";
import { enforceRateLimit } from "../domain/rateLimiter.js";
import {
  CategoryKey,
  FieldValidationStatus,
  resolveRoundWinner,
  SubmissionRecord,
  validateSubmissionAuto,
  VotableCategory,
  VoteRecord,
} from "../domain/roundValidation.js";
import {
  answerPayloadSchema,
  castVoteSchema,
  roomActionSchema,
  roundActionSchema,
} from "../domain/schemas.js";
import { GameLanguage } from "../domain/textNormalization.js";
import { requireAuthAndParse, SECURE_CALLABLE_OPTIONS } from "./authGuard.js";

const COUNTDOWN_MS = 3000;
const MIN_HUMAN_FINISH_MS = 1000;
const FLUSH_BUFFER_MS = 2000;
const VOTING_WINDOW_MS = 10000;
const ROOM_TTL_MS = 2 * 60 * 60 * 1000;

export const startGame = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roomActionSchema);
  await enforceRateLimit(db, uid, "startGame", 5, 60);

  const roomRef = db.collection("rooms").doc(data.roomId);

  await db.runTransaction(async (tx) => {
    const roomSnap = await tx.get(roomRef);
    if (!roomSnap.exists) {
      throw new HttpsError("not-found", "Room not found.");
    }
    const room = roomSnap.data()!;
    if (room.hostUid !== uid) {
      throw new HttpsError("permission-denied", "Only the host can start.");
    }
    if (room.status !== "lobby") {
      throw new HttpsError("failed-precondition", "Game already started.");
    }

    const playersSnap = await tx.get(
      roomRef.collection("players").where("connectionState", "!=", "removed")
    );
    if (playersSnap.size < 2 || playersSnap.size > 5) {
      throw new HttpsError(
        "failed-precondition",
        "At least 2 players are required to start."
      );
    }

    const language = room.gameLanguage as GameLanguage;
    const includeHard = Boolean(room.includeHardLetters);
    const letter = pickNextLetter(language, includeHard, []);

    const nowMs = Date.now();
    const startAt = Timestamp.fromMillis(nowMs);
    const countdownEndAt = Timestamp.fromMillis(nowMs + COUNTDOWN_MS);
    const expiresAt = Timestamp.fromMillis(nowMs + ROOM_TTL_MS);

    tx.set(roomRef.collection("rounds").doc("1"), {
      roundNumber: 1,
      letter,
      status: "countdown",
      countdownStartAt: startAt,
      countdownEndAt,
      lockedAt: null,
      votingEndAt: null,
      finishedCount: 0,
      firstFinisherUid: null,
      winnerUid: null,
      resolutionReason: null,
    });

    tx.update(roomRef, {
      status: "countdown",
      currentRound: 1,
      usedLetters: [letter],
      lastActivityAt: startAt,
      expiresAt,
    });
  });

  return { started: true };
});

export const finishRound = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, answerPayloadSchema);
  await enforceRateLimit(db, uid, "finishRound", 6, 30);

  const roomRef = db.collection("rooms").doc(data.roomId);
  const roundRef = roomRef.collection("rounds").doc(String(data.roundNumber));
  const playerRef = roomRef.collection("players").doc(uid);
  const subRef = roundRef.collection("submissions").doc(uid);

  const outcome = await db.runTransaction(async (tx) => {
    const [roomSnap, roundSnap, playerSnap, existingSub] = await Promise.all([
      tx.get(roomRef),
      tx.get(roundRef),
      tx.get(playerRef),
      tx.get(subRef),
    ]);

    if (!roomSnap.exists || !roundSnap.exists) {
      throw new HttpsError("not-found", "Active round not found.");
    }
    if (!playerSnap.exists || playerSnap.data()!.connectionState === "removed") {
      throw new HttpsError("permission-denied", "Not a room member.");
    }

    const room = roomSnap.data()!;
    const round = roundSnap.data()!;
    const nowMs = Date.now();
    const countdownEndMs = (round.countdownEndAt as Timestamp).toMillis();

    // Anti-cheat: reject finishes before countdown ends or faster than humanly possible
    if (nowMs < countdownEndMs + MIN_HUMAN_FINISH_MS) {
      throw new HttpsError(
        "failed-precondition",
        "Finish rejected: impossible completion timing."
      );
    }

    if (!["countdown", "playing", "locked", "voting"].includes(round.status as string)) {
      throw new HttpsError("failed-precondition", "Round is no longer accepting answers.");
    }

    if (existingSub.exists && (existingSub.data()!.finishOrder as number) > 0) {
      return { locked: true, autoValid: Boolean(existingSub.data()!.autoValid) };
    }

    const language = room.gameLanguage as GameLanguage;
    const validation = validateSubmissionAuto(
      {
        uid,
        country: data.country,
        animal: data.animal,
        name: data.name,
        object: data.object,
      },
      round.letter as string,
      language
    );

    const nowTs = Timestamp.fromMillis(nowMs);
    const currentFinishedCount = (round.finishedCount as number) ?? 0;
    const isAlreadyLocked = round.lockedAt != null;

    // If round isn't locked yet and caller's answers pass all auto-checks, lock the round!
    if (!isAlreadyLocked && validation.allValid) {
      const votingEndAt = Timestamp.fromMillis(
        nowMs + FLUSH_BUFFER_MS + VOTING_WINDOW_MS
      );

      tx.set(subRef, {
        uid,
        country: validation.sanitized.country,
        animal: validation.sanitized.animal,
        name: validation.sanitized.name,
        object: validation.sanitized.object,
        submittedAt: nowTs,
        finishOrder: currentFinishedCount + 1,
        autoValid: true,
        fieldStatus: validation.fieldStatus,
        isWinner: false,
      });

      tx.update(roundRef, {
        status: "voting",
        lockedAt: nowTs,
        votingEndAt,
        firstFinisherUid: uid,
        finishedCount: currentFinishedCount + 1,
      });

      tx.update(roomRef, {
        status: "voting",
        lastActivityAt: nowTs,
      });

      return { locked: true, autoValid: true, errors: {} };
    }

    // If round is not locked yet and caller failed auto-check, return errors so they can fix
    if (!isAlreadyLocked && !validation.allValid) {
      return {
        locked: false,
        autoValid: false,
        errors: validation.errors,
      };
    }

    // Round is already locked: accept as fallback finisher / flushed answer within grace window
    const lockedMs = (round.lockedAt as Timestamp | null)?.toMillis() ?? nowMs;
    if (nowMs - lockedMs > FLUSH_BUFFER_MS + VOTING_WINDOW_MS) {
      throw new HttpsError("deadline-exceeded", "Submission window closed.");
    }

    tx.set(subRef, {
      uid,
      country: validation.sanitized.country,
      animal: validation.sanitized.animal,
      name: validation.sanitized.name,
      object: validation.sanitized.object,
      submittedAt: nowTs,
      finishOrder: currentFinishedCount + 1,
      autoValid: validation.allValid,
      fieldStatus: validation.fieldStatus,
      isWinner: false,
    });

    tx.update(roundRef, {
      finishedCount: currentFinishedCount + 1,
    });

    return {
      locked: true,
      autoValid: validation.allValid,
      errors: validation.errors,
    };
  });

  return outcome;
});

export const castVote = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, castVoteSchema);
  await enforceRateLimit(db, uid, "castVote", 20, 30);

  const roomRef = db.collection("rooms").doc(data.roomId);
  const roundRef = roomRef.collection("rounds").doc(String(data.roundNumber));
  const playerRef = roomRef.collection("players").doc(uid);

  await db.runTransaction(async (tx) => {
    const [roundSnap, playerSnap] = await Promise.all([
      tx.get(roundRef),
      tx.get(playerRef),
    ]);

    if (!roundSnap.exists) {
      throw new HttpsError("not-found", "Round not found.");
    }
    if (!playerSnap.exists || playerSnap.data()!.connectionState === "removed") {
      throw new HttpsError("permission-denied", "Not a room member.");
    }

    const round = roundSnap.data()!;
    if (round.status !== "voting" && round.status !== "locked") {
      throw new HttpsError("failed-precondition", "Voting is not open.");
    }

    const votingEndMs = (round.votingEndAt as Timestamp | null)?.toMillis() ?? 0;
    if (Date.now() > votingEndMs + 1500) {
      throw new HttpsError("deadline-exceeded", "Voting window closed.");
    }

    // Strip any self-vote attempt
    const cleanedRejections: Record<string, VotableCategory[]> = {};
    for (const [targetUid, cats] of Object.entries(data.rejections)) {
      if (targetUid !== uid) {
        cleanedRejections[targetUid] = [...new Set(cats)];
      }
    }

    tx.set(roundRef.collection("votes").doc(uid), {
      voterUid: uid,
      rejections: cleanedRejections,
      updatedAt: Timestamp.now(),
    });
  });

  return { recorded: true };
});

/**
 * Shared transactional vote tally and round winner resolution used by both
 * the `finalizeVoting` callable and the scheduled sweep.
 */
export async function finalizeRoundVotingTx(
  roomId: string,
  roundNumber: number,
  force = false
): Promise<{ finalized: boolean; winnerUid: string | null }> {
  const db = getFirestore();
  const roomRef = db.collection("rooms").doc(roomId);
  const roundRef = roomRef.collection("rounds").doc(String(roundNumber));

  return db.runTransaction(async (tx) => {
    const [roomSnap, roundSnap, playersSnap, subsSnap, votesSnap] =
      await Promise.all([
        tx.get(roomRef),
        tx.get(roundRef),
        tx.get(roomRef.collection("players").where("connectionState", "!=", "removed")),
        tx.get(roundRef.collection("submissions")),
        tx.get(roundRef.collection("votes")),
      ]);

    if (!roomSnap.exists || !roundSnap.exists) {
      return { finalized: false, winnerUid: null };
    }
    const round = roundSnap.data()!;
    if (round.status !== "voting" && round.status !== "locked") {
      return { finalized: false, winnerUid: (round.winnerUid as string | null) ?? null };
    }

    const votingEndMs = (round.votingEndAt as Timestamp | null)?.toMillis() ?? 0;
    const activePlayerUids = playersSnap.docs.map((d) => d.id);
    const allVoted = votesSnap.size >= activePlayerUids.length;

    if (!force && !allVoted && Date.now() < votingEndMs) {
      return { finalized: false, winnerUid: null };
    }

    const submissions: SubmissionRecord[] = subsSnap.docs.map((d) => {
      const s = d.data();
      return {
        uid: d.id,
        country: (s.country as string) ?? "",
        animal: (s.animal as string) ?? "",
        name: (s.name as string) ?? "",
        object: (s.object as string) ?? "",
        submittedAtMs:
          (s.submittedAt as Timestamp | undefined)?.toMillis() ?? Date.now(),
        finishOrder: (s.finishOrder as number) ?? 0,
        autoValid: Boolean(s.autoValid),
        fieldStatus: s.fieldStatus as Record<CategoryKey, FieldValidationStatus>,
      };
    });

    const votes: VoteRecord[] = votesSnap.docs.map((d) => ({
      voterUid: d.id,
      rejections: (d.data().rejections as Record<string, VotableCategory[]>) ?? {},
    }));

    const outcome = resolveRoundWinner(submissions, votes, activePlayerUids);
    const now = Timestamp.now();

    for (const subUpdate of outcome.updatedSubmissions) {
      tx.update(roundRef.collection("submissions").doc(subUpdate.uid), {
        fieldStatus: subUpdate.fieldStatus,
        isWinner: subUpdate.isWinner,
      });
    }

    if (outcome.winnerUid) {
      tx.update(roomRef.collection("players").doc(outcome.winnerUid), {
        score: FieldValue.increment(1),
      });
    }

    const nextRoomStatus = activePlayerUids.length < 2 ? "finished" : "results";
    tx.update(roundRef, {
      status: "results",
      winnerUid: outcome.winnerUid,
      resolutionReason: outcome.resolutionReason,
    });

    tx.update(roomRef, {
      status: nextRoomStatus,
      endReason: activePlayerUids.length < 2 ? "insufficient_players" : null,
      lastActivityAt: now,
    });

    return { finalized: true, winnerUid: outcome.winnerUid };
  });
}

export const finalizeVoting = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roundActionSchema);

  const memberSnap = await db
    .collection("rooms")
    .doc(data.roomId)
    .collection("players")
    .doc(uid)
    .get();
  if (!memberSnap.exists || memberSnap.data()!.connectionState === "removed") {
    throw new HttpsError("permission-denied", "Not a room member.");
  }

  return finalizeRoundVotingTx(data.roomId, data.roundNumber, false);
});

export const advanceRound = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roomActionSchema);
  await enforceRateLimit(db, uid, "advanceRound", 5, 30);

  const roomRef = db.collection("rooms").doc(data.roomId);

  await db.runTransaction(async (tx) => {
    const roomSnap = await tx.get(roomRef);
    if (!roomSnap.exists) {
      throw new HttpsError("not-found", "Room not found.");
    }
    const room = roomSnap.data()!;
    if (room.hostUid !== uid) {
      throw new HttpsError("permission-denied", "Only the host can advance.");
    }
    if (room.status !== "results") {
      throw new HttpsError("failed-precondition", "Round is not in results state.");
    }

    const activeSnap = await tx.get(
      roomRef.collection("players").where("connectionState", "!=", "removed")
    );
    if (activeSnap.size < 2) {
      tx.update(roomRef, {
        status: "finished",
        endReason: "insufficient_players",
      });
      return;
    }

    const currentRound = room.currentRound as number;
    const totalRounds = room.totalRounds as number;

    if (currentRound >= totalRounds) {
      tx.update(roomRef, {
        status: "finished",
        endReason: "completed",
        lastActivityAt: Timestamp.now(),
      });
      return;
    }

    const nextRound = currentRound + 1;
    const usedLetters = (room.usedLetters as string[]) ?? [];
    const letter = pickNextLetter(
      room.gameLanguage as GameLanguage,
      Boolean(room.includeHardLetters),
      usedLetters
    );

    const nowMs = Date.now();
    const startAt = Timestamp.fromMillis(nowMs);
    const countdownEndAt = Timestamp.fromMillis(nowMs + COUNTDOWN_MS);

    tx.set(roomRef.collection("rounds").doc(String(nextRound)), {
      roundNumber: nextRound,
      letter,
      status: "countdown",
      countdownStartAt: startAt,
      countdownEndAt,
      lockedAt: null,
      votingEndAt: null,
      finishedCount: 0,
      firstFinisherUid: null,
      winnerUid: null,
      resolutionReason: null,
    });

    tx.update(roomRef, {
      status: "countdown",
      currentRound: nextRound,
      usedLetters: [...usedLetters, letter],
      lastActivityAt: startAt,
      expiresAt: Timestamp.fromMillis(nowMs + ROOM_TTL_MS),
    });
  });

  return { advanced: true };
});

export const playAgain = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roomActionSchema);

  const roomRef = db.collection("rooms").doc(data.roomId);
  await db.runTransaction(async (tx) => {
    const roomSnap = await tx.get(roomRef);
    if (!roomSnap.exists) {
      throw new HttpsError("not-found", "Room not found.");
    }
    const room = roomSnap.data()!;
    if (room.hostUid !== uid) {
      throw new HttpsError("permission-denied", "Only the host can reset.");
    }
    if (room.status !== "finished") {
      throw new HttpsError("failed-precondition", "Game has not finished yet.");
    }

    const playersSnap = await tx.get(
      roomRef.collection("players").where("connectionState", "!=", "removed")
    );
    for (const p of playersSnap.docs) {
      tx.update(p.ref, { score: 0 });
    }

    const nowMs = Date.now();
    tx.update(roomRef, {
      status: "lobby",
      currentRound: 0,
      usedLetters: [],
      endReason: null,
      lastActivityAt: Timestamp.fromMillis(nowMs),
      expiresAt: Timestamp.fromMillis(nowMs + ROOM_TTL_MS),
    });
  });

  return { reset: true };
});
