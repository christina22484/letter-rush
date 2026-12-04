import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { isValidCountry } from "../src/domain/countries.js";
import { getLetterPool, pickNextLetter } from "../src/domain/letters.js";
import { containsProfanity } from "../src/domain/profanityFilter.js";
import {
  resolveRoundWinner,
  validateSubmissionAuto,
} from "../src/domain/roundValidation.js";
import {
  normalizeArabic,
  normalizeEnglish,
  startsWithRoundLetter,
} from "../src/domain/textNormalization.js";

describe("Text normalization", () => {
  it("normalizes Arabic alef variants, taa marbuta, alef maqsura, tashkeel, and tatweel", () => {
    assert.equal(normalizeArabic("  أَحْمَـــد  "), "احمد");
    assert.equal(normalizeArabic("إِبْرَاهِيم"), "ابراهيم");
    assert.equal(normalizeArabic("آسْيَا"), "اسيا");
    assert.equal(normalizeArabic("زَرَافَة"), "زرافه");
    assert.equal(normalizeArabic("مُصْطَفَى"), "مصطفي");
  });

  it("normalizes English accents, case, and whitespace", () => {
    assert.equal(normalizeEnglish("  Côte   d'Ivoire "), "cote d'ivoire");
    assert.equal(normalizeEnglish("RÉSUMÉ"), "resume");
  });

  it("matches starting letters after normalization", () => {
    assert.equal(startsWithRoundLetter("أحمد", "ا", "ar"), true);
    assert.equal(startsWithRoundLetter("إيطاليا", "ا", "ar"), true);
    assert.equal(startsWithRoundLetter("Éclair", "E", "en"), true);
    assert.equal(startsWithRoundLetter("Egypt", "B", "en"), false);
  });
});

describe("Letter pool and non-repetition", () => {
  it("excludes X, Q, Z by default in English and includes them when toggled", () => {
    const standard = getLetterPool("en", false);
    assert.equal(standard.length, 23);
    assert.equal(standard.includes("X"), false);
    assert.equal(standard.includes("Q"), false);
    assert.equal(standard.includes("Z"), false);

    const full = getLetterPool("en", true);
    assert.equal(full.length, 26);
    assert.equal(full.includes("X"), true);
  });

  it("excludes ظ, ض, غ, ث by default in Arabic and includes them when toggled", () => {
    const standard = getLetterPool("ar", false);
    assert.equal(standard.length, 24);
    assert.equal(standard.includes("ظ"), false);
    assert.equal(standard.includes("ث"), false);

    const full = getLetterPool("ar", true);
    assert.equal(full.length, 28);
  });

  it("never picks an already used letter", () => {
    const used = getLetterPool("en", false).slice(0, 22);
    const picked = pickNextLetter("en", false, used);
    assert.equal(used.includes(picked), false);
  });
});

describe("Country catalog & profanity filter", () => {
  it("validates countries in both languages after normalization", () => {
    assert.equal(isValidCountry("Egypt", "en"), true);
    assert.equal(isValidCountry("CÔTE D'IVOIRE", "en"), true);
    assert.equal(isValidCountry("مِصْر", "ar"), true);
    assert.equal(isValidCountry("الإمارات", "ar"), true);
    assert.equal(isValidCountry("Atlantis", "en"), false);
  });

  it("detects English and Arabic profanity including diacritics and leetspeak", () => {
    assert.equal(containsProfanity("sh1t"), true);
    assert.equal(containsProfanity("شَرْمُوطَة"), true);
    assert.equal(containsProfanity("Elephant"), false);
    assert.equal(containsProfanity("فيل"), false);
  });
});

describe("Round validation and peer-vote fallback resolution", () => {
  it("validates a complete English submission", () => {
    const res = validateSubmissionAuto(
      {
        uid: "u1",
        country: "France",
        animal: "Fox",
        name: "Farah",
        object: "Fork",
      },
      "F",
      "en"
    );
    assert.equal(res.allValid, true);
  });

  it("rejects invalid country or short answer automatically", () => {
    const res = validateSubmissionAuto(
      {
        uid: "u1",
        country: "FakeLand",
        animal: "F",
        name: "Farah",
        object: "Fork",
      },
      "F",
      "en"
    );
    assert.equal(res.allValid, false);
    assert.equal(res.errors.country, "invalid_country");
    assert.equal(res.errors.animal, "too_short");
  });

  it("passes win to next valid finisher when first finisher is rejected by majority vote", () => {
    const subs = [
      {
        uid: "u1",
        country: "France",
        animal: "Flibber",
        name: "Farah",
        object: "Fork",
        submittedAtMs: 1000,
        finishOrder: 1,
        autoValid: true,
        fieldStatus: {
          country: "valid" as const,
          animal: "valid" as const,
          name: "valid" as const,
          object: "valid" as const,
        },
      },
      {
        uid: "u2",
        country: "Finland",
        animal: "Fox",
        name: "Fadi",
        object: "Fan",
        submittedAtMs: 1500,
        finishOrder: 2,
        autoValid: true,
        fieldStatus: {
          country: "valid" as const,
          animal: "valid" as const,
          name: "valid" as const,
          object: "valid" as const,
        },
      },
    ];

    const votes = [
      { voterUid: "u2", rejections: { u1: ["animal" as const] } },
      { voterUid: "u3", rejections: { u1: ["animal" as const] } },
    ];

    const outcome = resolveRoundWinner(subs, votes, ["u1", "u2", "u3"]);
    assert.equal(outcome.winnerUid, "u2");
    assert.equal(outcome.resolutionReason, "fallback_valid");
    assert.equal(
      outcome.updatedSubmissions.find((s) => s.uid === "u1")?.fieldStatus.animal,
      "rejected_by_vote"
    );
  });

  it("returns null winner when nobody qualifies", () => {
    const subs = [
      {
        uid: "u1",
        country: "France",
        animal: "Flibber",
        name: "Farah",
        object: "Fork",
        submittedAtMs: 1000,
        finishOrder: 1,
        autoValid: true,
        fieldStatus: {
          country: "valid" as const,
          animal: "valid" as const,
          name: "valid" as const,
          object: "valid" as const,
        },
      },
    ];
    const votes = [
      { voterUid: "u2", rejections: { u1: ["animal" as const] } },
      { voterUid: "u3", rejections: { u1: ["animal" as const] } },
    ];
    const outcome = resolveRoundWinner(subs, votes, ["u1", "u2", "u3"]);
    assert.equal(outcome.winnerUid, null);
    assert.equal(outcome.resolutionReason, "no_valid_answers");
  });
});
