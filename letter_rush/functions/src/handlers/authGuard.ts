import { CallableRequest, HttpsError } from "firebase-functions/v2/https";
import { ZodSchema } from "zod";

/**
 * Ensures the caller is authenticated (anonymous or signed-in) and validates
 * input payloads using the provided Zod schema.
 */
export function requireAuthAndParse<T>(
  request: CallableRequest<unknown>,
  schema: ZodSchema<T>
): { uid: string; data: T } {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required for this operation."
    );
  }

  const parsed = schema.safeParse(request.data ?? {});
  if (!parsed.success) {
    throw new HttpsError(
      "invalid-argument",
      `Invalid request payload: ${parsed.error.issues[0]?.message ?? "schema mismatch"}`
    );
  }

  return { uid: request.auth.uid, data: parsed.data };
}

/**
 * Standard callable options enforcing App Check in production.
 */
export const SECURE_CALLABLE_OPTIONS = {
  enforceAppCheck: true,
  consumeAppCheckToken: false,
  region: "europe-west1",
} as const;
