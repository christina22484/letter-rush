import { normalizeArabic, normalizeEnglish } from "./textNormalization.js";

/**
 * Bilingual profanity and hate-speech filter for English and Arabic.
 *
 * Uses normalized matching (Arabic diacritics/tatweel stripped + alef/taa/yaa folded;
 * English accents stripped + basic leetspeak folded) so obfuscated terms are caught.
 */
const BLOCKED_ENGLISH_TERMS: readonly string[] = [
  "fuck",
  "shit",
  "bitch",
  "asshole",
  "bastard",
  "dick",
  "pussy",
  "cunt",
  "whore",
  "slut",
  "faggot",
  "nigger",
  "nigga",
  "retard",
  "rape",
  "porn",
  "cock",
  "motherfucker",
  "bullshit",
];

const BLOCKED_ARABIC_TERMS: readonly string[] = [
  "كس",
  "كسمك",
  "زب",
  "زبي",
  "طيز",
  "شرموط",
  "شرموطه",
  "قحب",
  "قحبه",
  "منيك",
  "متناك",
  "نيك",
  "عاهره",
  "عاهر",
  "كلب بن كلب",
  "ابن الكلب",
  "خول",
  "عرص",
  "لبوه",
  "مخنث",
];

function foldEnglishLeetspeak(input: string): string {
  return normalizeEnglish(input)
    .replace(/0/g, "o")
    .replace(/1/g, "i")
    .replace(/3/g, "e")
    .replace(/4/g, "a")
    .replace(/5/g, "s")
    .replace(/7/g, "t")
    .replace(/@/g, "a")
    .replace(/\$/g, "s");
}

function tokenize(input: string): string[] {
  return input
    .split(/[\s.,!?;:'"()\-_/\\]+/)
    .map((t) => t.trim())
    .filter((t) => t.length > 0);
}

/**
 * Returns `true` if [rawText] contains blocked English or Arabic profanity.
 */
export function containsProfanity(rawText: string): boolean {
  const enFolded = foldEnglishLeetspeak(rawText);
  const enTokens = tokenize(enFolded);
  for (const term of BLOCKED_ENGLISH_TERMS) {
    if (enTokens.includes(term)) {
      return true;
    }
    // Also catch concatenated compound slurs >= 5 chars
    if (term.length >= 5 && enFolded.replace(/\s+/g, "").includes(term)) {
      return true;
    }
  }

  const arNormalized = normalizeArabic(rawText);
  const arTokens = tokenize(arNormalized);
  for (const rawTerm of BLOCKED_ARABIC_TERMS) {
    const term = normalizeArabic(rawTerm);
    if (term.includes(" ")) {
      if (arNormalized.includes(term)) {
        return true;
      }
    } else if (arTokens.includes(term)) {
      return true;
    }
  }

  return false;
}
