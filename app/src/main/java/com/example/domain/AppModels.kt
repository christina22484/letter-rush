package com.example.domain

import androidx.annotation.Keep
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentId
import com.google.firebase.firestore.IgnoreExtraProperties
import com.google.firebase.firestore.ServerTimestamp

enum class RoomStatus(val value: String) {
    LOBBY("lobby"),
    PLAYING("playing"),
    FINISHED("finished");

    companion object {
        fun fromValue(raw: String?): RoomStatus =
            entries.firstOrNull { it.value == raw } ?: LOBBY
    }
}

enum class RoundStatus(val value: String) {
    ACTIVE("active"),
    LOCKED("locked"),
    VOTING("voting"),
    RESULTS("results");

    companion object {
        fun fromValue(raw: String?): RoundStatus =
            entries.firstOrNull { it.value == raw } ?: ACTIVE
    }
}

enum class ConnectionStatus(val value: String) {
    ONLINE("online"),
    RECONNECTING("reconnecting"),
    OFFLINE("offline");

    companion object {
        fun fromValue(raw: String?): ConnectionStatus =
            entries.firstOrNull { it.value == raw } ?: ONLINE
    }
}

@Keep
@IgnoreExtraProperties
data class UserProfile(
    @DocumentId val id: String = "",
    val userId: String = "",
    val nickname: String = "",
    val preferredUiLocale: String = "en",
    val ageConfirmed: Boolean = true,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
)

@Keep
@IgnoreExtraProperties
data class Room(
    @DocumentId val id: String = "",
    val code: String = "",
    val hostUid: String = "",
    val status: String = RoomStatus.LOBBY.value,
    val gameLanguage: String = GameLanguage.EN.code,
    val totalRounds: Long = 5L,
    val includeHardLetters: Boolean = false,
    val currentRound: Long = 0L,
    val usedLetters: List<String> = emptyList(),
    val playerCount: Long = 1L,
    val memberUids: List<String> = emptyList(),
    val blockedUids: List<String> = emptyList(),
    val endReason: String = "",
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
) {
    val parsedStatus: RoomStatus get() = RoomStatus.fromValue(status)
    val parsedLanguage: GameLanguage get() = GameLanguage.fromCode(gameLanguage)
}

@Keep
@IgnoreExtraProperties
data class RoomPlayer(
    @DocumentId val id: String = "",
    val uid: String = "",
    val nickname: String = "",
    val hostFlag: Boolean = false,
    val connectionState: String = ConnectionStatus.ONLINE.value,
    val score: Long = 0L,
    val lastScoredRound: Long = 0L,
    val memberUids: List<String> = emptyList(),
    @ServerTimestamp val joinedAt: Timestamp? = null,
    @ServerTimestamp val lastSeenAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
)

@Keep
@IgnoreExtraProperties
data class RoundDoc(
    @DocumentId val id: String = "",
    val roundNumber: Long = 1L,
    val letter: String = "",
    val status: String = RoundStatus.ACTIVE.value,
    val countdownSeconds: Long = 3L,
    val votingSeconds: Long = 10L,
    val finishedCount: Long = 0L,
    val firstFinisherUid: String? = null,
    val winnerUid: String? = null,
    val resolutionReason: String = "",
    val memberUids: List<String> = emptyList(),
    @ServerTimestamp val startedAt: Timestamp? = null,
    @ServerTimestamp val lockedAt: Timestamp? = null,
    @ServerTimestamp val votingStartedAt: Timestamp? = null,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
) {
    val parsedStatus: RoundStatus get() = RoundStatus.fromValue(status)
}

@Keep
@IgnoreExtraProperties
data class SubmissionDoc(
    @DocumentId val id: String = "",
    val uid: String = "",
    val country: String = "",
    val animal: String = "",
    val personName: String = "",
    val objectItem: String = "",
    val finishOrder: Long = 0L,
    val autoValid: Boolean = false,
    val countryValid: Boolean = false,
    val revealed: Boolean = false,
    val memberUids: List<String> = emptyList(),
    @ServerTimestamp val submittedAt: Timestamp? = null,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
)

@Keep
@IgnoreExtraProperties
data class VoteDoc(
    @DocumentId val id: String = "",
    val voterUid: String = "",
    val rejectedKeys: List<String> = emptyList(),
    val memberUids: List<String> = emptyList(),
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null,
)
