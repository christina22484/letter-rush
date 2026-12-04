import { randomInt } from "node:crypto";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, Firestore, getFirestore, Timestamp } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { z } from "zod";

import { containsProfanity } from "../domain/profanityFilter.js";
import { enforceRateLimit } from "../domain/rateLimiter.js";
import {
  createRoomSchema,
  joinRoomSchema,
  kickPlayerSchema,
  roomActionSchema,
} from "../domain/schemas.js";
import { sanitizeUserText } from "../domain/textNormalization.js";
import { requireAuthAndParse, SECURE_CALLABLE_OPTIONS } from "./authGuard.js";

const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_PLAYERS = 5;
const ROOM_TTL_MS = 2 * 60 * 60 * 1000; // 2 hours

function generateRoomCode(): string {
  let code = "";
  for (let i = 0; i < 6; i++) {
    code += CODE_ALPHABET[randomInt(0, CODE_ALPHABET.length)];
  }
  return code;
}

/**
 * Removes a player cleanly from a room inside an existing transaction or standalone,
 * handles host migration to the earliest active player, and gracefully ends the
 * game if fewer than 2 active players remain during an active match.
 */
export async function removePlayerFromRoomTx(
  db: Firestore,
  roomId: string,
  targetUid: string,
  options: { blockPlayer?: boolean } = {}
): Promise<void> {
  const roomRef = db.collection("rooms").doc(roomId);
  const playersSnap = await roomRef.collection("players").get();
  const roomSnap = await roomRef.get();
  if (!roomSnap.exists) {
    return;
  }

  const roomData = roomSnap.data()!;
  const targetDoc = playersSnap.docs.find((d) => d.id === targetUid);
  if (!targetDoc) {
    return;
  }

  const batch = db.batch();
  const now = Timestamp.now();

  if (targetDoc.data().connectionState !== "removed") {
    batch.update(targetDoc.ref, {
      connectionState: "removed",
      isHost: false,
      disconnectedAt: now,
    });
  }

  const remainingActive = playersSnap.docs
    .filter((d) => d.id !== targetUid && d.data().connectionState !== "removed")
    .sort((a, b) => {
      const aTime = (a.data().joinedAt as Timestamp | undefined)?.toMillis() ?? 0;
      const bTime = (b.data().joinedAt as Timestamp | undefined)?.toMillis() ?? 0;
      return aTime - bTime;
    });

  const roomUpdates: Record<string, unknown> = {
    playerCount: remainingActive.length,
    lastActivityAt: now,
    expiresAt: Timestamp.fromMillis(now.toMillis() + ROOM_TTL_MS),
  };

  if (options.blockPlayer) {
    roomUpdates.blockedUids = FieldValue.arrayUnion(targetUid);
  }

  if (remainingActive.length === 0) {
    roomUpdates.status = "finished";
    roomUpdates.endReason = "expired";
    batch.update(roomRef, roomUpdates);
    await batch.commit();
    return;
  }

  // Host migration: pass host role to earliest-joined remaining active player
  if (roomData.hostUid === targetUid) {
    const nextHost = remainingActive[0];
    roomUpdates.hostUid = nextHost.id;
    batch.update(nextHost.ref, { isHost: true });
  }

  // End active match gracefully if only 1 active player remains
  const activePlayStates = new Set([
    "countdown",
    "playing",
    "locked",
    "voting",
    "results",
  ]);
  if (remainingActive.length < 2 && activePlayStates.has(roomData.status as string)) {
    roomUpdates.status = "finished";
    roomUpdates.endReason = "insufficient_players";
  }

  batch.update(roomRef, roomUpdates);
  await batch.commit();
}

export const createRoom = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, createRoomSchema);
  await enforceRateLimit(db, uid, "createRoom", 5, 60);

  const nickname = sanitizeUserText(data.nickname);
  if (nickname.length < 2 || containsProfanity(nickname)) {
    throw new HttpsError("invalid-argument", "Nickname is not allowed.");
  }

  const nowMs = Date.now();
  const now = Timestamp.fromMillis(nowMs);
  const expiresAt = Timestamp.fromMillis(nowMs + ROOM_TTL_MS);
  const roomRef = db.collection("rooms").doc();

  // Retry random 6-char code generation if collision occurs
  let createdCode = "";
  for (let attempt = 0; attempt < 5; attempt++) {
    const candidate = generateRoomCode();
    const codeRef = db.collection("roomCodes").doc(candidate);

    try {
      await db.runTransaction(async (tx) => {
        const existing = await tx.get(codeRef);
        if (existing.exists) {
          const exp = (existing.data()?.expiresAt as Timestamp | undefined)?.toMillis() ?? 0;
          if (exp > nowMs) {
            throw new Error("CODE_COLLISION");
          }
        }

        tx.set(codeRef, {
          roomId: roomRef.id,
          expiresAt,
        });

        tx.set(roomRef, {
          code: candidate,
          hostUid: uid,
          status: "lobby",
          gameLanguage: data.gameLanguage,
          totalRounds: data.totalRounds,
          includeHardLetters: data.includeHardLetters,
          currentRound: 0,
          usedLetters: [],
          playerCount: 1,
          blockedUids: [],
          endReason: null,
          createdAt: now,
          lastActivityAt: now,
          expiresAt,
        });

        tx.set(roomRef.collection("players").doc(uid), {
          uid,
          nickname,
          isHost: true,
          connectionState: "connected",
          lastSeenAt: now,
          disconnectedAt: null,
          score: 0,
          joinedAt: now,
        });
      });

      createdCode = candidate;
      break;
    } catch (err) {
      if ((err as Error).message !== "CODE_COLLISION") {
        throw err;
      }
    }
  }

  if (!createdCode) {
    throw new HttpsError("aborted", "Could not allocate a room code. Retry.");
  }

  return { roomId: roomRef.id, code: createdCode };
});

export const joinRoom = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, joinRoomSchema);
  await enforceRateLimit(db, uid, "joinRoom", 10, 60);

  const nickname = sanitizeUserText(data.nickname);
  if (nickname.length < 2 || containsProfanity(nickname)) {
    throw new HttpsError("invalid-argument", "Nickname is not allowed.");
  }

  const nowMs = Date.now();
  const now = Timestamp.fromMillis(nowMs);
  const expiresAt = Timestamp.fromMillis(nowMs + ROOM_TTL_MS);

  const codeSnap = await db.collection("roomCodes").doc(data.code).get();
  if (!codeSnap.exists) {
    throw new HttpsError("not-found", "Room not found or expired.");
  }
  const roomId = codeSnap.data()!.roomId as string;
  const roomRef = db.collection("rooms").doc(roomId);

  await db.runTransaction(async (tx) => {
    const roomSnap = await tx.get(roomRef);
    if (!roomSnap.exists) {
      throw new HttpsError("not-found", "Room not found or expired.");
    }

    const room = roomSnap.data()!;
    const roomExpiresMs = (room.expiresAt as Timestamp).toMillis();
    if (roomExpiresMs <= nowMs || room.status === "finished") {
      throw new HttpsError("not-found", "Room has expired.");
    }

    const blockedUids = (room.blockedUids as string[]) ?? [];
    if (blockedUids.includes(uid)) {
      throw new HttpsError("permission-denied", "You are blocked from this room.");
    }

    const playerRef = roomRef.collection("players").doc(uid);
    const playerSnap = await tx.get(playerRef);

    // Rejoining within 60s grace window restores connection state
    if (playerSnap.exists && playerSnap.data()!.connectionState !== "removed") {
      tx.update(playerRef, {
        nickname,
        connectionState: "connected",
        lastSeenAt: now,
        disconnectedAt: null,
      });
      tx.update(roomRef, { lastActivityAt: now, expiresAt });
      return;
    }

    if (room.status !== "lobby") {
      throw new HttpsError("failed-precondition", "Game already in progress.");
    }

    const currentCount = (room.playerCount as number) ?? 0;
    if (currentCount >= MAX_PLAYERS) {
      throw new HttpsError("resource-exhausted", "Room is full (max 5 players).");
    }

    tx.set(playerRef, {
      uid,
      nickname,
      isHost: false,
      connectionState: "connected",
      lastSeenAt: now,
      disconnectedAt: null,
      score: 0,
      joinedAt: now,
    });

    tx.update(roomRef, {
      playerCount: currentCount + 1,
      lastActivityAt: now,
      expiresAt,
    });
  });

  return { roomId };
});

export const heartbeat = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roomActionSchema);
  await enforceRateLimit(db, uid, "heartbeat", 12, 60);

  const playerRef = db
    .collection("rooms")
    .doc(data.roomId)
    .collection("players")
    .doc(uid);

  const snap = await playerRef.get();
  if (!snap.exists || snap.data()!.connectionState === "removed") {
    throw new HttpsError("permission-denied", "Not an active member.");
  }

  const now = Timestamp.now();
  await playerRef.update({
    connectionState: "connected",
    lastSeenAt: now,
    disconnectedAt: null,
  });

  return { serverNowMs: now.toMillis() };
});

export const leaveRoom = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, roomActionSchema);
  await removePlayerFromRoomTx(db, data.roomId, uid, { blockPlayer: false });
  return { success: true };
});

export const kickPlayer = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid, data } = requireAuthAndParse(request, kickPlayerSchema);

  if (uid === data.targetUid) {
    throw new HttpsError("invalid-argument", "Host cannot kick themselves.");
  }

  const roomSnap = await db.collection("rooms").doc(data.roomId).get();
  if (!roomSnap.exists) {
    throw new HttpsError("not-found", "Room not found.");
  }
  if (roomSnap.data()!.hostUid !== uid) {
    throw new HttpsError("permission-denied", "Only the host can kick players.");
  }

  await removePlayerFromRoomTx(db, data.roomId, data.targetUid, {
    blockPlayer: true,
  });
  return { success: true };
});

export const deleteAccount = onCall(SECURE_CALLABLE_OPTIONS, async (request) => {
  const db = getFirestore();
  const { uid } = requireAuthAndParse(request, z.object({}));

  // Remove player from any active rooms
  const playerDocs = await db
    .collectionGroup("players")
    .where("uid", "==", uid)
    .where("connectionState", "!=", "removed")
    .get();

  for (const doc of playerDocs.docs) {
    const roomRef = doc.ref.parent.parent;
    if (roomRef) {
      await removePlayerFromRoomTx(db, roomRef.id, uid);
    }
  }

  await db.collection("users").doc(uid).delete();
  await getAuth().deleteUser(uid);
  return { deleted: true };
});
