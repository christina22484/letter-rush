package com.example.domain

/**
 * Bilingual profanity and slurs filter checked on nicknames and round answers.
 * Operates on normalized text so diacritics, accents, or tatweel cannot bypass it.
 */
object ProfanityFilter {

    private val blockedEnglishWords = setOf(
        "ass", "asshole", "bastard", "bitch", "bullshit", "cock", "crap",
        "cunt", "damn", "dick", "dumbass", "fag", "faggot", "fuck",
        "fucker", "fucking", "motherfucker", "nigga", "nigger", "piss",
        "porn", "prick", "pussy", "rape", "shit", "slut", "whore", "wtf"
    )

    private val blockedArabicWords = setOf(
        "كس", "طيز", "زب", "زبي", "شرموط", "شرموطه", "قحبه",
        "منيك", "متناك", "ابن الكلب", "ابن الحرام", "يلعن", "لعنه",
        "خول", "عرص", "وسخ", "حقير", "تفو", "عاهره", "مخنث"
    ).map { TextNormalizer.normalizeArabic(it) }.toSet()

    private val nonAlnumEnRegex = Regex("[^a-z0-9\\s]")

    fun containsProfanity(input: String): Boolean {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return false

        val enNormalized = TextNormalizer.normalizeEnglish(trimmed)
            .replace(nonAlnumEnRegex, " ")
        val enTokens = enNormalized.split(" ").filter { it.isNotEmpty() }
        for (token in enTokens) {
            if (token in blockedEnglishWords) return true
        }
        val enCollapsed = enNormalized.replace(" ", "")
        for (bad in blockedEnglishWords) {
            if (bad.length >= 4 && enCollapsed.contains(bad)) return true
        }

        val arNormalized = TextNormalizer.normalizeArabic(trimmed)
        val arTokens = arNormalized.split(" ").filter { it.isNotEmpty() }
        for (token in arTokens) {
            if (token in blockedArabicWords) return true
        }
        for (phrase in blockedArabicWords) {
            if (phrase.length >= 3 && arNormalized.contains(phrase)) return true
        }

        return false
    }
}
