package com.example.data

import com.example.domain.GameLanguage
import com.example.domain.LetterPool
import com.example.domain.Room
import com.example.domain.RoomPlayer
import com.example.domain.RoomStatus
import com.example.domain.RoundDoc
import com.example.domain.RoundStatus
import com.example.domain.RoundValidation
import com.example.domain.SubmissionDoc
import com.example.domain.VoteDoc
import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.auth
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.snapshots
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.tasks.await

class GameRepository(
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth,
) {

    private fun requireUserId(): String =
        auth.currentUser?.uid
            ?: throw IllegalStateException("User must be signed in with Google before accessing Firestore.")

    fun observeRounds(roomId: String, currentUid: String): Flow<List<RoundDoc>> = flow {
        val path = "rooms/$roomId/rounds"
        emitAll(
            db.collection("rooms").document(roomId)
                .collection("rounds")
                .whereArrayContains("memberUids", currentUid)
                .snapshots()
                .map { snapshot ->
                    snapshot.toObjects(
                        RoundDoc::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE,
                    ).sortedBy { it.roundNumber }
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == currentUid) {
                        handleFirestoreError(exceptionToLog, OperationType.LIST, path)
                    }
                    throw error
                }
        )
    }

    fun observeMySubmission(
        roomId: String,
        roundId: String,
        currentUid: String,
    ): Flow<SubmissionDoc?> = flow {
        val path = "rooms/$roomId/rounds/$roundId/submissions"
        emitAll(
            db.collection("rooms").document(roomId)
                .collection("rounds").document(roundId)
                .collection("submissions")
                .whereArrayContains("memberUids", currentUid)
                .whereEqualTo("uid", currentUid)
                .snapshots()
                .map { snapshot ->
                    snapshot.toObjects(
                        SubmissionDoc::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE,
                    ).firstOrNull()
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == currentUid) {
                        handleFirestoreError(exceptionToLog, OperationType.LIST, path)
                    }
                    throw error
                }
        )
    }

    fun observeRevealedSubmissions(
        roomId: String,
        roundId: String,
        currentUid: String,
    ): Flow<List<SubmissionDoc>> = flow {
        val path = "rooms/$roomId/rounds/$roundId/submissions"
        emitAll(
            db.collection("rooms").document(roomId)
                .collection("rounds").document(roundId)
                .collection("submissions")
                .whereArrayContains("memberUids", currentUid)
                .whereEqualTo("revealed", true)
                .snapshots()
                .map { snapshot ->
                    snapshot.toObjects(
                        SubmissionDoc::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE,
                    ).sortedWith(
                        compareBy<SubmissionDoc> { if (it.finishOrder > 0L) it.finishOrder else Long.MAX_VALUE }
                            .thenBy { it.uid }
                    )
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == currentUid) {
                        handleFirestoreError(exceptionToLog, OperationType.LIST, path)
                    }
                    throw error
                }
        )
    }

    fun observeVotes(
        roomId: String,
        roundId: String,
        currentUid: String,
    ): Flow<List<VoteDoc>> = flow {
        val path = "rooms/$roomId/rounds/$roundId/votes"
        emitAll(
            db.collection("rooms").document(roomId)
                .collection("rounds").document(roundId)
                .collection("votes")
                .whereArrayContains("memberUids", currentUid)
                .snapshots()
                .map { snapshot ->
                    snapshot.toObjects(
                        VoteDoc::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE,
                    )
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == currentUid) {
                        handleFirestoreError(exceptionToLog, OperationType.LIST, path)
                    }
                    throw error
                }
        )
    }

    suspend fun startNextRound(roomId: String, allowSoloPreview: Boolean = false): Result<Unit> {
        val roomRef = db.collection("rooms").document(roomId)
        return try {
            val hostUid = requireUserId()
            db.runTransaction { tx ->
                val roomSnap = tx.get(roomRef)
                val room = roomSnap.toObject(Room::class.java)
                    ?: error("Room does not exist")
                check(room.hostUid == hostUid) { "Only host can start rounds" }
                check(room.playerCount >= 2L || (allowSoloPreview && room.playerCount >= 1L)) {
                    "Need at least 2 players to start"
                }
                if (room.status == RoomStatus.FINISHED.value) return@runTransaction Unit

                val nextRoundNumber = room.currentRound + 1L
                if (nextRoundNumber > room.totalRounds) {
                    tx.update(
                        roomRef,
                        mapOf(
                            "status" to RoomStatus.FINISHED.value,
                            "endReason" to "completed",
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                    return@runTransaction Unit
                }

                val roundRef = roomRef.collection("rounds").document("round_$nextRoundNumber")
                val existingRound = tx.get(roundRef)
                if (existingRound.exists()) return@runTransaction Unit

                val nextLetter = LetterPool.pickNextLetter(
                    language = room.parsedLanguage,
                    includeHardLetters = room.includeHardLetters,
                    usedLetters = room.usedLetters,
                )

                tx.update(
                    roomRef,
                    mapOf(
                        "status" to RoomStatus.PLAYING.value,
                        "currentRound" to nextRoundNumber,
                        "usedLetters" to (room.usedLetters + nextLetter).take(28),
                        "updatedAt" to FieldValue.serverTimestamp(),
                    ),
                )

                tx.set(
                    roundRef,
                    mapOf(
                        "roundNumber" to nextRoundNumber,
                        "letter" to nextLetter,
                        "status" to RoundStatus.ACTIVE.value,
                        "countdownSeconds" to 3L,
                        "votingSeconds" to 10L,
                        "finishedCount" to 0L,
                        "resolutionReason" to "",
                        "memberUids" to room.memberUids,
                        "startedAt" to FieldValue.serverTimestamp(),
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp(),
                    ),
                )
                Unit
            }.await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, roomRef.path)
            Result.failure(e)
        }
    }

    suspend fun finishRound(
        roomId: String,
        roundId: String,
        memberUids: List<String>,
        country: String,
        animal: String,
        personName: String,
        objectItem: String,
        autoValid: Boolean,
        countryValid: Boolean,
    ): Result<Unit> {
        val roundRef = db.collection("rooms").document(roomId).collection("rounds").document(roundId)
        return try {
            val uid = requireUserId()
            require(autoValid) { "All 4 fields must be valid before pressing Finish" }
            val subRef = roundRef.collection("submissions").document(uid)

            db.runTransaction { tx ->
                val roundSnap = tx.get(roundRef)
                val round = roundSnap.toObject(RoundDoc::class.java)
                    ?: error("Round not found")
                val subSnap = tx.get(subRef)

                if (round.status == RoundStatus.VOTING.value || round.status == RoundStatus.RESULTS.value) {
                    return@runTransaction Unit
                }

                val existingOrder = if (subSnap.exists()) {
                    (subSnap.getLong("finishOrder") ?: 0L)
                } else 0L

                val newOrder = if (existingOrder > 0L) existingOrder else (round.finishedCount + 1L).coerceAtMost(5L)
                val newFinishedCount = if (existingOrder > 0L) round.finishedCount else newOrder

                val roundUpdates = mutableMapOf<String, Any>(
                    "status" to RoundStatus.LOCKED.value,
                    "finishedCount" to newFinishedCount,
                    "updatedAt" to FieldValue.serverTimestamp(),
                )
                if (round.firstFinisherUid.isNullOrBlank()) {
                    roundUpdates["firstFinisherUid"] = uid
                    roundUpdates["lockedAt"] = FieldValue.serverTimestamp()
                }
                tx.update(roundRef, roundUpdates)

                writeSubmissionInTx(
                    tx = tx,
                    subRef = subRef,
                    subExists = subSnap.exists(),
                    uid = uid,
                    memberUids = memberUids,
                    country = country,
                    animal = animal,
                    personName = personName,
                    objectItem = objectItem,
                    finishOrder = newOrder,
                    autoValid = autoValid,
                    countryValid = countryValid,
                    revealed = true,
                )
                Unit
            }.await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, roundRef.path)
            Result.failure(e)
        }
    }

    suspend fun flushAnswersOnLock(
        roomId: String,
        roundId: String,
        memberUids: List<String>,
        country: String,
        animal: String,
        personName: String,
        objectItem: String,
        autoValid: Boolean,
        countryValid: Boolean,
    ): Result<Unit> {
        val roundRef = db.collection("rooms").document(roomId).collection("rounds").document(roundId)
        return try {
            val uid = requireUserId()
            val subRef = roundRef.collection("submissions").document(uid)
            db.runTransaction { tx ->
                val subSnap = tx.get(subRef)
                if (subSnap.exists() && subSnap.getBoolean("revealed") == true) {
                    return@runTransaction Unit
                }
                writeSubmissionInTx(
                    tx = tx,
                    subRef = subRef,
                    subExists = subSnap.exists(),
                    uid = uid,
                    memberUids = memberUids,
                    country = country,
                    animal = animal,
                    personName = personName,
                    objectItem = objectItem,
                    finishOrder = 0L,
                    autoValid = autoValid,
                    countryValid = countryValid,
                    revealed = true,
                )
                Unit
            }.await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, roundRef.path)
            Result.failure(e)
        }
    }

    private fun writeSubmissionInTx(
        tx: com.google.firebase.firestore.Transaction,
        subRef: com.google.firebase.firestore.DocumentReference,
        subExists: Boolean,
        uid: String,
        memberUids: List<String>,
        country: String,
        animal: String,
        personName: String,
        objectItem: String,
        finishOrder: Long,
        autoValid: Boolean,
        countryValid: Boolean,
        revealed: Boolean,
    ) {
        val c = country.trim().take(60)
        val a = animal.trim().take(60)
        val n = personName.trim().take(60)
        val o = objectItem.trim().take(60)

        if (!subExists) {
            tx.set(
                subRef,
                mapOf(
                    "uid" to uid,
                    "country" to c,
                    "animal" to a,
                    "personName" to n,
                    "objectItem" to o,
                    "finishOrder" to finishOrder,
                    "autoValid" to autoValid,
                    "countryValid" to countryValid,
                    "revealed" to revealed,
                    "memberUids" to memberUids.take(5),
                    "submittedAt" to FieldValue.serverTimestamp(),
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
        } else {
            tx.update(
                subRef,
                mapOf(
                    "country" to c,
                    "animal" to a,
                    "personName" to n,
                    "objectItem" to o,
                    "finishOrder" to finishOrder,
                    "autoValid" to autoValid,
                    "countryValid" to countryValid,
                    "revealed" to revealed,
                    "submittedAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
        }
    }

    suspend fun startVoting(roomId: String, roundId: String): Result<Unit> {
        val roundRef = db.collection("rooms").document(roomId).collection("rounds").document(roundId)
        return try {
            requireUserId()
            db.runTransaction { tx ->
                val snap = tx.get(roundRef)
                val round = snap.toObject(RoundDoc::class.java) ?: return@runTransaction Unit
                if (round.status == RoundStatus.LOCKED.value) {
                    tx.update(
                        roundRef,
                        mapOf(
                            "status" to RoundStatus.VOTING.value,
                            "votingStartedAt" to FieldValue.serverTimestamp(),
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                }
                Unit
            }.await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, roundRef.path)
            Result.failure(e)
        }
    }

    suspend fun submitVotes(
        roomId: String,
        roundId: String,
        memberUids: List<String>,
        rejectedKeys: Set<String>,
    ): Result<Unit> {
        val roundRef = db.collection("rooms").document(roomId).collection("rounds").document(roundId)
        return try {
            val uid = requireUserId()
            val voteRef = roundRef.collection("votes").document(uid)
            val cleanedKeys = rejectedKeys.take(30)
            db.runTransaction { tx ->
                val roundSnap = tx.get(roundRef)
                if (roundSnap.getString("status") != RoundStatus.VOTING.value) return@runTransaction Unit
                val voteSnap = tx.get(voteRef)
                if (!voteSnap.exists()) {
                    tx.set(
                        voteRef,
                        mapOf(
                            "voterUid" to uid,
                            "rejectedKeys" to cleanedKeys,
                            "memberUids" to memberUids.take(5),
                            "createdAt" to FieldValue.serverTimestamp(),
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                } else {
                    tx.update(
                        voteRef,
                        mapOf(
                            "rejectedKeys" to cleanedKeys,
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                }
                Unit
            }.await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, roundRef.path)
            Result.failure(e)
        }
    }

    suspend fun resolveRoundResults(
        roomId: String,
        roundId: String,
        roundNumber: Long,
        targetLetter: String,
        language: GameLanguage,
        activePlayerCount: Int,
    ): Result<Unit> {
        val roomRef = db.collection("rooms").document(roomId)
        val roundRef = roomRef.collection("rounds").document(roundId)
        return try {
            val uid = requireUserId()
            val submissions = roundRef.collection("submissions")
                .whereArrayContains("memberUids", uid)
                .whereEqualTo("revealed", true)
                .get()
                .await()
                .toObjects(SubmissionDoc::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)

            val votes = roundRef.collection("votes")
                .whereArrayContains("memberUids", uid)
                .get()
                .await()
                .toObjects(VoteDoc::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)

            val outcome = RoundValidation.resolveRound(
                submissions = submissions,
                votes = votes,
                activePlayerCount = activePlayerCount,
                targetLetter = targetLetter,
                language = language,
            )

            db.runTransaction { tx ->
                val roundSnap = tx.get(roundRef)
                val round = roundSnap.toObject(RoundDoc::class.java) ?: return@runTransaction Unit
                if (round.status == RoundStatus.RESULTS.value) return@runTransaction Unit

                val winnerUid = outcome.winnerUid
                val winnerSnap = if (!winnerUid.isNullOrBlank()) {
                    tx.get(roomRef.collection("players").document(winnerUid))
                } else null

                val roundUpdates = mutableMapOf<String, Any>(
                    "status" to RoundStatus.RESULTS.value,
                    "resolutionReason" to outcome.resolutionReason,
                    "updatedAt" to FieldValue.serverTimestamp(),
                )
                if (!winnerUid.isNullOrBlank()) {
                    roundUpdates["winnerUid"] = winnerUid
                }
                tx.update(roundRef, roundUpdates)

                if (winnerSnap != null && winnerSnap.exists()) {
                    val player = winnerSnap.toObject(RoomPlayer::class.java)
                    if (player != null && player.lastScoredRound < roundNumber) {
                        tx.update(
                            winnerSnap.reference,
                            mapOf(
                                "score" to (player.score + 1L).coerceAtMost(20L),
                                "lastScoredRound" to roundNumber,
                                "updatedAt" to FieldValue.serverTimestamp(),
                            ),
                        )
                    }
                }
                Unit
            }.await()

            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, roundRef.path)
            Result.failure(e)
        }
    }

    suspend fun finishGame(roomId: String, endReason: String = "completed"): Result<Unit> {
        val roomRef = db.collection("rooms").document(roomId)
        return try {
            requireUserId()
            roomRef.update(
                mapOf(
                    "status" to RoomStatus.FINISHED.value,
                    "endReason" to endReason,
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, roomRef.path)
            Result.failure(e)
        }
    }
}
