package com.example.domain

import java.security.SecureRandom

enum class GameLanguage(val code: String) {
    EN("en"),
    AR("ar");

    companion object {
        fun fromCode(raw: String?): GameLanguage =
            entries.firstOrNull { it.code.equals(raw, ignoreCase = true) } ?: EN
    }
}

object LetterPool {
    private val secureRandom = SecureRandom()

    private val englishAll = ('A'..'Z').map { it.toString() }
    private val englishHard = setOf("X", "Q", "Z")

    private val arabicAll = listOf(
        "أ", "ب", "ت", "ث", "ج", "ح", "خ", "د", "ذ", "ر", "ز", "س", "ش", "ص",
        "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ك", "ل", "م", "ن", "ه", "و", "ي"
    )
    private val arabicHard = setOf("ظ", "ض", "غ", "ث")

    fun availableLetters(
        language: GameLanguage,
        includeHardLetters: Boolean,
        usedLetters: List<String> = emptyList(),
    ): List<String> {
        val base = when (language) {
            GameLanguage.EN -> if (includeHardLetters) englishAll else englishAll.filterNot { it in englishHard }
            GameLanguage.AR -> if (includeHardLetters) arabicAll else arabicAll.filterNot { it in arabicHard }
        }
        val normalizedUsed = usedLetters.map { TextNormalizer.normalize(it, language) }.toSet()
        return base.filterNot { TextNormalizer.normalize(it, language) in normalizedUsed }
    }

    fun pickNextLetter(
        language: GameLanguage,
        includeHardLetters: Boolean,
        usedLetters: List<String>,
    ): String {
        val pool = availableLetters(language, includeHardLetters, usedLetters)
        val candidates = pool.ifEmpty {
            // Fallback only if all 23+ letters were somehow exhausted
            availableLetters(language, includeHardLetters = true, usedLetters = emptyList())
        }
        return candidates[secureRandom.nextInt(candidates.size)]
    }
}
