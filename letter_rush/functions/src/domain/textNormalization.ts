/**
 * Bilingual text normalization and sanitization utilities shared across
 * Cloud Functions validation, country matching, and profanity screening.
 */

export type GameLanguage = "en" | "ar";

const ARABIC_DIACRITICS_REGEX = /[\u064B-\u065F\u0670\u06D6-\u06ED]/g;
const ARABIC_TATWEEL_REGEX = /\u0640/g;
const CONTROL_CHARS_REGEX = /[\u0000-\u001F\u007F]/g;
const COMBINING_MARKS_REGEX = /[\u0300-\u036f]/g;
const MULTI_SPACE_REGEX = /\s+/g;

/**
 * Strips control characters and collapses extraneous whitespace without altering
 * display casing or Arabic characters.
 */
export function sanitizeUserText(raw: string): string {
  return raw
    .replace(CONTROL_CHARS_REGEX, "")
    .replace(/[<>]/g, "")
    .replace(MULTI_SPACE_REGEX, " ")
    .trim();
}

/**
 * Normalizes Arabic text according to game rules:
 * - أ إ آ ٱ -> ا
 * - ة -> ه
 * - ى -> ي
 * - Strips tashkeel (diacritics) and tatweel (ـ)
 * - Trims and collapses whitespace
 */
export function normalizeArabic(input: string): string {
  return sanitizeUserText(input)
    .replace(ARABIC_DIACRITICS_REGEX, "")
    .replace(ARABIC_TATWEEL_REGEX, "")
    .replace(/[أإآٱ]/g, "ا")
    .replace(/ة/g, "ه")
    .replace(/ى/g, "ي")
    .trim();
}

/**
 * Normalizes English text:
 * - Strips diacritical accents via NFKD decomposition
 * - Lowercases and trims/collapses whitespace
 */
export function normalizeEnglish(input: string): string {
  return sanitizeUserText(input)
    .normalize("NFKD")
    .replace(COMBINING_MARKS_REGEX, "")
    .toLowerCase()
    .trim();
}

/**
 * Normalizes an answer or letter in the specified game language.
 */
export function normalizeByLanguage(input: string, language: GameLanguage): string {
  return language === "ar" ? normalizeArabic(input) : normalizeEnglish(input);
}

/**
 * Extracts the normalized starting character of an answer, skipping leading
 * non-letter punctuation if present, and compares it to the round letter.
 */
export function startsWithRoundLetter(
  answer: string,
  roundLetter: string,
  language: GameLanguage
): boolean {
  const normalizedAnswer = normalizeByLanguage(answer, language);
  const normalizedLetter = normalizeByLanguage(roundLetter, language);
  if (!normalizedAnswer || !normalizedLetter) {
    return false;
  }
  return normalizedAnswer.startsWith(normalizedLetter);
}

/**
 * Returns the effective character length after normalization (excluding spaces).
 */
export function normalizedCharLength(answer: string, language: GameLanguage): number {
  return normalizeByLanguage(answer, language).replace(/\s+/g, "").length;
}
