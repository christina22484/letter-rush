package com.example.domain

import java.text.Normalizer
import java.util.Locale

/**
 * Normalizes Arabic and English user answers and letters before validation or comparison.
 *
 * Arabic rules:
 * - Strip tashkeel (diacritics \u064B-\u065F, \u0670, \u06D6-\u06ED) and tatweel (ـ \u0640)
 * - Normalize alef variants: أ إ آ ٱ -> ا
 * - Normalize taa marbuta: ة -> ه
 * - Normalize alef maqsura: ى -> ي
 * - Trim and collapse whitespace
 *
 * English rules:
 * - Trim, collapse whitespace, NFD strip accents/diacritics, and lowercase
 */
object TextNormalizer {

    private val arabicDiacriticsRegex = Regex("[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")
    private val multiWhitespaceRegex = Regex("\\s+")
    private val combiningMarksRegex = Regex("\\p{InCombiningDiacriticalMarks}+")

    fun normalizeArabic(input: String): String {
        val cleaned = input.trim()
            .replace(arabicDiacriticsRegex, "")
            .replace(multiWhitespaceRegex, " ")
        val sb = StringBuilder(cleaned.length)
        for (ch in cleaned) {
            sb.append(
                when (ch) {
                    'أ', 'إ', 'آ', 'ٱ' -> 'ا'
                    'ة' -> 'ه'
                    'ى' -> 'ي'
                    else -> ch
                }
            )
        }
        return sb.toString()
    }

    fun normalizeEnglish(input: String): String {
        val trimmed = input.trim().replace(multiWhitespaceRegex, " ")
        val decomposed = Normalizer.normalize(trimmed, Normalizer.Form.NFD)
        return combiningMarksRegex.replace(decomposed, "").lowercase(Locale.US)
    }

    fun normalize(input: String, language: GameLanguage): String {
        return when (language) {
            GameLanguage.AR -> normalizeArabic(input)
            GameLanguage.EN -> normalizeEnglish(input)
        }
    }

    fun startsWithLetter(answer: String, targetLetter: String, language: GameLanguage): Boolean {
        val normAnswer = normalize(answer, language)
        val normLetter = normalize(targetLetter, language)
        if (normAnswer.isEmpty() || normLetter.isEmpty()) return false
        return normAnswer.startsWith(normLetter)
    }

    fun hasMinimumLength(answer: String, language: GameLanguage, minLength: Int = 2): Boolean {
        val compact = normalize(answer, language).replace(" ", "")
        return compact.length >= minLength
    }
}
