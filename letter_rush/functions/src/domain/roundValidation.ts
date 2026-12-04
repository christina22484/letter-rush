import { isValidCountry } from "./countries.js";
import { containsProfanity } from "./profanityFilter.js";
import {
  GameLanguage,
  normalizedCharLength,
  sanitizeUserText,
  startsWithRoundLetter,
} from "./textNormalization.js";

export type CategoryKey = "country" | "animal" | "name" | "object";
export type VotableCategory = "animal" | "name" | "object";
export type FieldValidationStatus =
  | "valid"
  | "invalid_auto"
  | "rejected_by_vote";

export interface SubmissionInput {
  uid: string;
  country: string;
  animal: string;
  name: string;
  object: string;
}

export interface AutoValidationResult {
  allValid: boolean;
  sanitized: Record<CategoryKey, string>;
  fieldStatus: Record<CategoryKey, FieldValidationStatus>;
  errors: Partial<Record<CategoryKey, string>>;
}

export interface SubmissionRecord extends SubmissionInput {
  submittedAtMs: number;
  finishOrder: number;
  autoValid: boolean;
  fieldStatus: Record<CategoryKey, FieldValidationStatus>;
}

export interface VoteRecord {
  voterUid: string;
  rejections: Record<string, VotableCategory[]>;
}

export interface TallyOutcome {
  winnerUid: string | null;
  resolutionReason: "first_valid" | "fallback_valid" | "no_valid_answers";
  updatedSubmissions: Array<{
    uid: string;
    fieldStatus: Record<CategoryKey, FieldValidationStatus>;
    isWinner: boolean;
  }>;
}

/**
 * Performs server-authoritative automatic validation on all 4 fields:
 * - Non-empty and >= 2 normalized chars
 * - Starts with [roundLetter] after language normalization
 * - Passes bilingual profanity filter
 * - Country exists in bundled EN/AR country catalog
 */
export function validateSubmissionAuto(
  input: SubmissionInput,
  roundLetter: string,
  language: GameLanguage
): AutoValidationResult {
  const sanitized: Record<CategoryKey, string> = {
    country: sanitizeUserText(input.country),
    animal: sanitizeUserText(input.animal),
    name: sanitizeUserText(input.name),
    object: sanitizeUserText(input.object),
  };

  const fieldStatus: Record<CategoryKey, FieldValidationStatus> = {
    country: "valid",
    animal: "valid",
    name: "valid",
    object: "valid",
  };

  const errors: Partial<Record<CategoryKey, string>> = {};
  const categories: CategoryKey[] = ["country", "animal", "name", "object"];

  for (const cat of categories) {
    const val = sanitized[cat];
    if (!val) {
      fieldStatus[cat] = "invalid_auto";
      errors[cat] = "empty";
      continue;
    }
    if (normalizedCharLength(val, language) < 2) {
      fieldStatus[cat] = "invalid_auto";
      errors[cat] = "too_short";
      continue;
    }
    if (!startsWithRoundLetter(val, roundLetter, language)) {
      fieldStatus[cat] = "invalid_auto";
      errors[cat] = "wrong_letter";
      continue;
    }
    if (containsProfanity(val)) {
      fieldStatus[cat] = "invalid_auto";
      errors[cat] = "profanity";
      continue;
    }
    if (cat === "country" && !isValidCountry(val, language)) {
      fieldStatus[cat] = "invalid_auto";
      errors[cat] = "invalid_country";
    }
  }

  const allValid = categories.every((cat) => fieldStatus[cat] === "valid");
  return { allValid, sanitized, fieldStatus, errors };
}

/**
 * Tallies peer rejections and determines the round winner.
 *
 * - A field (animal/name/object) is rejected if strictly more than half of
 *   eligible voters (all active players except the submission author) rejected it.
 * - Finishers are checked in chronological order (`submittedAtMs`, then `finishOrder`).
 * - The first finisher with all 4 fields valid wins the round.
 */
export function resolveRoundWinner(
  submissions: readonly SubmissionRecord[],
  votes: readonly VoteRecord[],
  activePlayerUids: readonly string[]
): TallyOutcome {
  const activeSet = new Set(activePlayerUids);
  const votableCategories: VotableCategory[] = ["animal", "name", "object"];

  const sorted = [...submissions].sort((a, b) => {
    if (a.submittedAtMs !== b.submittedAtMs) {
      return a.submittedAtMs - b.submittedAtMs;
    }
    return a.finishOrder - b.finishOrder;
  });

  let winnerUid: string | null = null;
  let firstAutoValidUid: string | null = null;

  const updatedSubmissions = sorted.map((sub) => {
    const nextStatus: Record<CategoryKey, FieldValidationStatus> = {
      ...sub.fieldStatus,
    };

    // Eligible voters = active players excluding the author of this submission
    const eligibleVoterCount = [...activeSet].filter((id) => id !== sub.uid).length;
    const majorityThreshold = Math.floor(eligibleVoterCount / 2) + 1;

    if (eligibleVoterCount > 0) {
      for (const cat of votableCategories) {
        if (nextStatus[cat] !== "valid") {
          continue;
        }
        let rejectCount = 0;
        for (const vote of votes) {
          if (vote.voterUid === sub.uid || !activeSet.has(vote.voterUid)) {
            continue;
          }
          const rejectedCats = vote.rejections[sub.uid] ?? [];
          if (rejectedCats.includes(cat)) {
            rejectCount += 1;
          }
        }
        if (rejectCount >= majorityThreshold) {
          nextStatus[cat] = "rejected_by_vote";
        }
      }
    }

    if (sub.autoValid && firstAutoValidUid === null) {
      firstAutoValidUid = sub.uid;
    }

    const allFinalValid =
      nextStatus.country === "valid" &&
      nextStatus.animal === "valid" &&
      nextStatus.name === "valid" &&
      nextStatus.object === "valid" &&
      sub.finishOrder > 0;

    let isWinner = false;
    if (allFinalValid && winnerUid === null) {
      winnerUid = sub.uid;
      isWinner = true;
    }

    return {
      uid: sub.uid,
      fieldStatus: nextStatus,
      isWinner,
    };
  });

  let resolutionReason: TallyOutcome["resolutionReason"] = "no_valid_answers";
  if (winnerUid !== null) {
    resolutionReason =
      winnerUid === firstAutoValidUid ? "first_valid" : "fallback_valid";
  }

  return {
    winnerUid,
    resolutionReason,
    updatedSubmissions,
  };
}
