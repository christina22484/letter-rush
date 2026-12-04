import { getFirestore, Timestamp } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";

import { finalizeRoundVotingTx } from "../handlers/gameHandlers.js";
import { removePlayerFromRoomTx } from "../handlers/roomHandlers.js";

const STALE_HEARTBEAT_MS = 25 * 1000;
const DISCONNECT_GRACE_MS = 60 * 1000;

/**
 * Scheduled maintenance job running every minute to:
 * 1. Mark silent players as `disconnected`.
 * 2. Remove players past the 60-second reconnect grace period (with host migration / <2 end).
 * 3. Finalize voting rounds whose 10s deadline passed without a client trigger.
 * 4. Expire rooms past their 2-hour inactivity deadline.
 */
export const roomMaintenanceSweep = onSchedule(
  { schedule: "every 1 minutes", region: "europe-west1" },
  async () => {
    const db = getFirestore();
    const nowMs = Date.now();
    const now = Timestamp.fromMillis(nowMs);

    // 1. Flag stale connected players as disconnected
    const staleCutoff = Timestamp.fromMillis(nowMs - STALE_HEARTBEAT_MS);
    const stalePlayers = await db
      .collectionGroup("players")
      .where("connectionState", "==", "connected")
      .where("lastSeenAt", "<", staleCutoff)
      .limit(100)
      .get();

    for (const doc of stalePlayers.docs) {
      await doc.ref.update({
        connectionState: "disconnected",
        disconnectedAt: now,
      });
    }

    // 2. Remove disconnected players past the 60s grace window
    const graceCutoff = Timestamp.fromMillis(nowMs - DISCONNECT_GRACE_MS);
    const expiredDisconnected = await db
      .collectionGroup("players")
      .where("connectionState", "==", "disconnected")
      .where("disconnectedAt", "<", graceCutoff)
      .limit(100)
      .get();

    for (const doc of expiredDisconnected.docs) {
      const roomRef = doc.ref.parent.parent;
      if (roomRef) {
        await removePlayerFromRoomTx(db, roomRef.id, doc.id);
      }
    }

    // 3. Finalize voting rounds past deadline
    const votingRooms = await db
      .collection("rooms")
      .where("status", "==", "voting")
      .limit(50)
      .get();

    for (const roomDoc of votingRooms.docs) {
      const roundNum = roomDoc.data().currentRound as number;
      if (roundNum > 0) {
        await finalizeRoundVotingTx(roomDoc.id, roundNum, false);
      }
    }

    // 4. Mark expired rooms finished
    const expiredRooms = await db
      .collection("rooms")
      .where("status", "in", ["lobby", "countdown", "playing", "locked", "voting", "results"])
      .where("expiresAt", "<", now)
      .limit(50)
      .get();

    for (const roomDoc of expiredRooms.docs) {
      await roomDoc.ref.update({
        status: "finished",
        endReason: "expired",
      });
    }
  }
);
