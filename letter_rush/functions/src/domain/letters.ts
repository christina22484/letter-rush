import { randomInt } from "node:crypto";
import { GameLanguage } from "./textNormalization.js";

const ENGLISH_ALPHABET: readonly string[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("");
const ENGLISH_HARD_LETTERS = new Set<string>(["X", "Q", "Z"]);

const ARABIC_ALPHABET: readonly string[] = [
  "ا", "ب", "ت", "ث", "ج", "ح", "خ", "د", "ذ", "ر", "ز", "س", "ش", "ص",
  "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ك", "ل", "م", "ن", "ه", "و", "ي",
];
const ARABIC_HARD_LETTERS = new Set<string>(["ظ", "ض", "غ", "ث"]);

/**
 * Returns the full eligible alphabet for [language] respecting [includeHardLetters].
 */
export function getLetterPool(
  language: GameLanguage,
  includeHardLetters: boolean
): string[] {
  if (language === "ar") {
    return includeHardLetters
      ? [...ARABIC_ALPHABET]
      : ARABIC_ALPHABET.filter((ch) => !ARABIC_HARD_LETTERS.has(ch));
  }
  return includeHardLetters
    ? [...ENGLISH_ALPHABET]
    : ENGLISH_ALPHABET.filter((ch) => !ENGLISH_HARD_LETTERS.has(ch));
}

/**
 * Cryptographically picks a random unused letter from the eligible pool.
 * Throws if all eligible letters have already been used in the game.
 */
export function pickNextLetter(
  language: GameLanguage,
  includeHardLetters: boolean,
  usedLetters: readonly string[]
): string {
  const used = new Set(usedLetters);
  const available = getLetterPool(language, includeHardLetters).filter(
    (letter) => !used.has(letter)
  );
  if (available.length === 0) {
    throw new Error("No unused letters remain in pool");
  }
  const index = randomInt(0, available.length);
  return available[index];
}
