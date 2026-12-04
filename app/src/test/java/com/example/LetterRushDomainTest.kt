package com.example

import com.example.domain.AnswerFieldKey
import com.example.domain.CountryCatalog
import com.example.domain.FieldCheckStatus
import com.example.domain.GameLanguage
import com.example.domain.LetterPool
import com.example.domain.ProfanityFilter
import com.example.domain.QrMatrixGenerator
import com.example.domain.RoundValidation
import com.example.domain.SubmissionDoc
import com.example.domain.TextNormalizer
import com.example.domain.VoteDoc
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LetterRushDomainTest {

    @Test
    fun `arabic normalization strips diacritics tatweel and unifies alef taa maqsura`() {
        assertEquals("اسد", TextNormalizer.normalizeArabic("  أَسَـدٌ  "))
        assertEquals("مدرسه", TextNormalizer.normalizeArabic("مَدْرَسَة"))
        assertEquals("ليلي", TextNormalizer.normalizeArabic("لَيْلَى"))
        assertEquals("امارات", TextNormalizer.normalizeArabic("إِمَارَات"))
        assertTrue(TextNormalizer.startsWithLetter("إسراء", "أ", GameLanguage.AR))
    }

    @Test
    fun `english normalization handles accents whitespace and casing`() {
        assertEquals("cafe", TextNormalizer.normalizeEnglish("  Café  "))
        assertTrue(TextNormalizer.startsWithLetter("álamo", "A", GameLanguage.EN))
    }

    @Test
    fun `country catalog validates bilingual country names after normalization`() {
        assertTrue(CountryCatalog.isValidCountry("Egypt", GameLanguage.EN))
        assertTrue(CountryCatalog.isValidCountry("united states", GameLanguage.EN))
        assertFalse(CountryCatalog.isValidCountry("Atlantis", GameLanguage.EN))

        assertTrue(CountryCatalog.isValidCountry("مِصْر", GameLanguage.AR))
        assertTrue(CountryCatalog.isValidCountry("السعودية", GameLanguage.AR))
        assertFalse(CountryCatalog.isValidCountry("مدينة وهمية", GameLanguage.AR))
    }

    @Test
    fun `profanity filter blocks english and arabic profanity even with diacritics`() {
        assertTrue(ProfanityFilter.containsProfanity("bullshit"))
        assertTrue(ProfanityFilter.containsProfanity("شَـرْمُوطَة"))
        assertFalse(ProfanityFilter.containsProfanity("Butterfly"))
        assertFalse(ProfanityFilter.containsProfanity("فراشة"))
    }

    @Test
    fun `letter pool excludes hard letters by default and prevents repeats`() {
        val enDefault = LetterPool.availableLetters(GameLanguage.EN, includeHardLetters = false)
        assertEquals(23, enDefault.size)
        assertFalse("X" in enDefault)
        assertFalse("Q" in enDefault)
        assertFalse("Z" in enDefault)

        val enHard = LetterPool.availableLetters(GameLanguage.EN, includeHardLetters = true)
        assertEquals(26, enHard.size)

        val arDefault = LetterPool.availableLetters(GameLanguage.AR, includeHardLetters = false)
        assertEquals(24, arDefault.size)
        assertFalse("ظ" in arDefault)
        assertFalse("ض" in arDefault)
        assertFalse("غ" in arDefault)
        assertFalse("ث" in arDefault)

        val picked = LetterPool.pickNextLetter(
            GameLanguage.EN,
            includeHardLetters = false,
            usedLetters = enDefault.drop(1),
        )
        assertEquals(enDefault.first(), picked)
    }

    @Test
    fun `round validation resolves fallback winner when first finisher rejected by majority`() {
        val subs = listOf(
            SubmissionDoc(
                uid = "p1",
                country = "Brazil",
                animal = "Badger",
                personName = "Bzzzz",
                objectItem = "Book",
                finishOrder = 1L,
                autoValid = true,
                countryValid = true,
                revealed = true,
            ),
            SubmissionDoc(
                uid = "p2",
                country = "Belgium",
                animal = "Bear",
                personName = "Bella",
                objectItem = "Bottle",
                finishOrder = 2L,
                autoValid = true,
                countryValid = true,
                revealed = true,
            ),
        )
        // 3 active players -> 2 peers per player -> majority > 1 (needs 2 rejections)
        val votes = listOf(
            VoteDoc(voterUid = "p2", rejectedKeys = listOf("p1:personName")),
            VoteDoc(voterUid = "p3", rejectedKeys = listOf("p1:personName")),
        )

        val outcome = RoundValidation.resolveRound(
            submissions = subs,
            votes = votes,
            activePlayerCount = 3,
            targetLetter = "B",
            language = GameLanguage.EN,
        )

        assertEquals("p2", outcome.winnerUid)
        assertEquals("fallback_finisher", outcome.resolutionReason)
    }

    @Test
    fun `round validation handles no valid finishers gracefully`() {
        val check = RoundValidation.validateAllFields(
            country = "Mars",
            animal = "Bear",
            personName = "Bob",
            objectItem = "Box",
            targetLetter = "B",
            language = GameLanguage.EN,
        )
        assertEquals(FieldCheckStatus.WRONG_LETTER, check.country)
        assertFalse(check.allValid)

        val outcome = RoundValidation.resolveRound(
            submissions = listOf(
                SubmissionDoc(uid = "p1", country = "Mars", animal = "Bear", personName = "Bob", objectItem = "Box", finishOrder = 1L)
            ),
            votes = emptyList(),
            activePlayerCount = 2,
            targetLetter = "B",
            language = GameLanguage.EN,
        )
        assertNull(outcome.winnerUid)
        assertEquals("no_valid_answers", outcome.resolutionReason)
    }

    @Test
    fun `qr matrix generator produces valid 25x25 matrix with matching format info strips`() {
        val grid = QrMatrixGenerator.generate("letterrush://join/AB23CD")
        assertEquals(25, grid.size)
        assertEquals(25, grid[0].size)
        // Top-left finder pattern center & corners are dark
        assertTrue(grid[0][0])
        assertTrue(grid[3][3])
        assertFalse(grid[1][1])
        // Always-dark module at (x=8, y=17) -> grid[17][8]
        assertTrue(grid[17][8])
        // Both redundant copies of the 15-bit format strip must match identically
        val copy1 = (0..5).map { grid[it][8] } +
            listOf(grid[7][8], grid[8][8], grid[8][7]) +
            (9 until 15).map { grid[8][14 - it] }
        val copy2 = (0 until 7).map { grid[24 - it][8] } +
            (7 until 15).map { grid[8][25 - 15 + it] }
        assertEquals(copy1, copy2)
    }
}
