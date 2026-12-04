import { Firestore, Timestamp } from "firebase-admin/firestore";
import { HttpsError } from "firebase-functions/v2/https";

/**
 * Transaction-backed sliding-window rate limiter stored in `rateLimits/{key}`
 * (inaccessible to clients via Firestore rules).
 */
export async function enforceRateLimit(
  db: Firestore,
  uid: string,
  action: string,
  maxRequests: number,
  windowSeconds: number
): Promise<void> {
  const key = `${uid}_${action}`;
  const ref = db.collection("rateLimits").doc(key);
  const nowMs = Date.now();
  const windowMs = windowSeconds * 1000;

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      tx.set(ref, {
        windowStartMs: nowMs,
        count: 1,
        updatedAt: Timestamp.fromMillis(nowMs),
      });
      return;
    }

    const data = snap.data() as { windowStartMs: number; count: number };
    if (nowMs - data.windowStartMs > windowMs) {
      tx.set(ref, {
        windowStartMs: nowMs,
        count: 1,
        updatedAt: Timestamp.fromMillis(nowMs),
      });
      return;
    }

    if (data.count >= maxRequests) {
      throw new HttpsError(
        "resource-exhausted",
        `Rate limit exceeded for ${action}. Please wait a moment.`
      );
    }

    tx.update(ref, {
      count: data.count + 1,
      updatedAt: Timestamp.fromMillis(nowMs),
    });
  });
}
