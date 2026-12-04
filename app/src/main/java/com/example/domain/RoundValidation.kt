package com.example.domain

enum class FieldCheckStatus {
    VALID,
    EMPTY,
    TOO_SHORT,
    WRONG_LETTER,
    PROFANITY,
    COUNTRY_UNKNOWN,
}

enum class AnswerFieldKey(val storageKey: String) {
    COUNTRY("country"),
    ANIMAL("animal"),
    PERSON_NAME("personName"),
    OBJECT_ITEM("objectItem"),
}

data class RoundAutoValidation(
    val country: FieldCheckStatus,
    val animal: FieldCheckStatus,
    val personName: FieldCheckStatus,
    val objectItem: FieldCheckStatus,
) {
    val allValid: Boolean
        get() = country == FieldCheckStatus.VALID &&
            animal == FieldCheckStatus.VALID &&
            personName == FieldCheckStatus.VALID &&
            objectItem == FieldCheckStatus.VALID

    val countryValid: Boolean get() = country == FieldCheckStatus.VALID
}

data class EvaluatedSubmission(
    val submission: SubmissionDoc,
    val countryValid: Boolean,
    val animalValid: Boolean,
    val personNameValid: Boolean,
    val objectItemValid: Boolean,
    val animalRejectedByPeers: Boolean,
    val personNameRejectedByPeers: Boolean,
    val objectItemRejectedByPeers: Boolean,
) {
    val allValid: Boolean
        get() = countryValid && animalValid && personNameValid && objectItemValid
}

data class RoundOutcome(
    val winnerUid: String?,
    val resolutionReason: String,
    val evaluatedSubmissions: List<EvaluatedSubmission>,
)

object RoundValidation {

    fun checkField(
        answer: String,
        targetLetter: String,
        language: GameLanguage,
        requireCountryCatalog: Boolean,
    ): FieldCheckStatus {
        val trimmed = answer.trim()
        if (trimmed.isEmpty()) return FieldCheckStatus.EMPTY
        if (!TextNormalizer.hasMinimumLength(trimmed, language, 2)) return FieldCheckStatus.TOO_SHORT
        if (!TextNormalizer.startsWithLetter(trimmed, targetLetter, language)) return FieldCheckStatus.WRONG_LETTER
        if (ProfanityFilter.containsProfanity(trimmed)) return FieldCheckStatus.PROFANITY
        if (requireCountryCatalog && !CountryCatalog.isValidCountry(trimmed, language)) {
            return FieldCheckStatus.COUNTRY_UNKNOWN
        }
        return FieldCheckStatus.VALID
    }

    fun validateAllFields(
        country: String,
        animal: String,
        personName: String,
        objectItem: String,
        targetLetter: String,
        language: GameLanguage,
    ): RoundAutoValidation {
        return RoundAutoValidation(
            country = checkField(country, targetLetter, language, requireCountryCatalog = true),
            animal = checkField(animal, targetLetter, language, requireCountryCatalog = false),
            personName = checkField(personName, targetLetter, language, requireCountryCatalog = false),
            objectItem = checkField(objectItem, targetLetter, language, requireCountryCatalog = false),
        )
    }

    fun voteKey(targetUid: String, field: AnswerFieldKey): String = "$targetUid:${field.storageKey}"

    /**
     * Evaluates all revealed submissions and peer rejection votes to determine the round winner.
     *
     * Rules:
     * - Country must pass auto-validation + CountryCatalog.
     * - Animal, Name, Object must pass auto-validation and NOT receive a strict majority of
     *   peer "reject" votes from other active players in the room (`rejectCount > peerCount / 2.0`).
     * - If the first finisher (`finishOrder == 1`) is valid across all 4 fields, they win.
     * - Otherwise, the win passes chronologically (`finishOrder > 0`, ascending; then `submittedAt`)
     *   to the next finisher with all 4 valid answers.
     * - If nobody pressed Finish with 4 valid answers (or everyone failed), no winner this round.
     */
    fun resolveRound(
        submissions: List<SubmissionDoc>,
        votes: List<VoteDoc>,
        activePlayerCount: Int,
        targetLetter: String,
        language: GameLanguage,
    ): RoundOutcome {
        val peerVotersCount = maxOf(0, activePlayerCount - 1)
        val rejectionCounts = mutableMapOf<String, Int>()
        for (vote in votes) {
            for (key in vote.rejectedKeys.distinct()) {
                // Prevent self-voting from ever counting against oneself or skewing counts
                val targetUid = key.substringBefore(':', "")
                if (targetUid.isNotEmpty() && targetUid != vote.voterUid) {
                    rejectionCounts[key] = (rejectionCounts[key] ?: 0) + 1
                }
            }
        }

        fun isMajorityRejected(targetUid: String, field: AnswerFieldKey): Boolean {
            if (peerVotersCount <= 0) return false
            val count = rejectionCounts[voteKey(targetUid, field)] ?: 0
            return count * 2 > peerVotersCount
        }

        val evaluated = submissions.map { sub ->
            val auto = validateAllFields(
                country = sub.country,
                animal = sub.animal,
                personName = sub.personName,
                objectItem = sub.objectItem,
                targetLetter = targetLetter,
                language = language,
            )
            val animalRej = isMajorityRejected(sub.uid, AnswerFieldKey.ANIMAL)
            val nameRej = isMajorityRejected(sub.uid, AnswerFieldKey.PERSON_NAME)
            val objectRej = isMajorityRejected(sub.uid, AnswerFieldKey.OBJECT_ITEM)

            EvaluatedSubmission(
                submission = sub,
                countryValid = auto.country == FieldCheckStatus.VALID,
                animalValid = auto.animal == FieldCheckStatus.VALID && !animalRej,
                personNameValid = auto.personName == FieldCheckStatus.VALID && !nameRej,
                objectItemValid = auto.objectItem == FieldCheckStatus.VALID && !objectRej,
                animalRejectedByPeers = animalRej,
                personNameRejectedByPeers = nameRej,
                objectItemRejectedByPeers = objectRej,
            )
        }

        val orderedFinishers = evaluated
            .filter { it.submission.finishOrder > 0L }
            .sortedWith(
                compareBy<EvaluatedSubmission> { it.submission.finishOrder }
                    .thenBy { it.submission.submittedAt?.seconds ?: Long.MAX_VALUE }
                    .thenBy { it.submission.submittedAt?.nanoseconds ?: Int.MAX_VALUE }
            )

        val validFinisher = orderedFinishers.firstOrNull { it.allValid }
        val firstFinisher = orderedFinishers.firstOrNull()

        return when {
            validFinisher != null && firstFinisher != null && validFinisher.submission.uid == firstFinisher.submission.uid -> {
                RoundOutcome(
                    winnerUid = validFinisher.submission.uid,
                    resolutionReason = "first_finisher",
                    evaluatedSubmissions = evaluated,
                )
            }
            validFinisher != null -> {
                RoundOutcome(
                    winnerUid = validFinisher.submission.uid,
                    resolutionReason = "fallback_finisher",
                    evaluatedSubmissions = evaluated,
                )
            }
            else -> {
                RoundOutcome(
                    winnerUid = null,
                    resolutionReason = "no_valid_answers",
                    evaluatedSubmissions = evaluated,
                )
            }
        }
    }
}
