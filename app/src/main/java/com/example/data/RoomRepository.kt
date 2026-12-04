package com.example.data

import com.example.domain.ConnectionStatus
import com.example.domain.GameLanguage
import com.example.domain.Room
import com.example.domain.RoomPlayer
import com.example.domain.RoomStatus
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
import java.security.SecureRandom

sealed class JoinRoomError(message: String) : Exception(message) {
    data object NotFound : JoinRoomError("Room not found")
    data object Full : JoinRoomError("Room is full")
    data object AlreadyStarted : JoinRoomError("Game already started")
    data object Blocked : JoinRoomError("Blocked from room")
}

class RoomRepository(
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth,
) {
    private val random = SecureRandom()

    private fun requireUserId(): String =
        auth.currentUser?.uid
            ?: throw IllegalStateException("User must be signed in with Google before accessing Firestore.")

    private fun generateRoomCode(): String {
        val alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        return buildString(6) {
            repeat(6) { append(alphabet[random.nextInt(alphabet.length)]) }
        }
    }

    fun observeRoom(roomId: String): Flow<Room?> = flow {
        val uid = requireUserId()
        val path = "rooms/$roomId"
        emitAll(
            db.collection("rooms").document(roomId)
                .snapshots()
                .map { snapshot ->
                    if (!snapshot.exists()) null
                    else snapshot.toObject(Room::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == uid) {
                        handleFirestoreError(exceptionToLog, OperationType.GET, path)
                    }
                    throw error
                }
        )
    }

    fun observePlayers(roomId: String, currentUid: String): Flow<List<RoomPlayer>> = flow {
        val path = "rooms/$roomId/players"
        emitAll(
            db.collection("rooms").document(roomId)
                .collection("players")
                .whereArrayContains("memberUids", currentUid)
                .snapshots()
                .map { snapshot ->
                    snapshot.toObjects(
                        RoomPlayer::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE,
                    ).sortedWith(
                        compareByDescending<RoomPlayer> { it.hostFlag }
                            .thenBy { it.joinedAt?.seconds ?: Long.MAX_VALUE }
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

    suspend fun createRoom(
        nickname: String,
        gameLanguage: GameLanguage,
        totalRounds: Int,
        includeHardLetters: Boolean,
    ): Result<String> {
        var logPath = "rooms"
        return try {
            val uid = requireUserId()
            val cleanNick = nickname.trim().take(20)
            require(cleanNick.length >= 2) { "Nickname must be at least 2 characters" }
            val rounds = totalRounds.coerceIn(1, 20).toLong()

            var chosenCode: String? = null
            repeat(6) {
                val candidate = generateRoomCode()
                val existing = db.collection("roomCodes").document(candidate).get().await()
                if (!existing.exists()) {
                    chosenCode = candidate
                    return@repeat
                }
            }
            val code = chosenCode ?: generateRoomCode()
            val roomRef = db.collection("rooms").document()
            val roomId = roomRef.id
            logPath = roomRef.path

            val codeRef = db.collection("roomCodes").document(code)
            val playerRef = roomRef.collection("players").document(uid)

            val batch = db.batch()
            batch.set(
                roomRef,
                mapOf(
                    "code" to code,
                    "hostUid" to uid,
                    "status" to RoomStatus.LOBBY.value,
                    "gameLanguage" to gameLanguage.code,
                    "totalRounds" to rounds,
                    "includeHardLetters" to includeHardLetters,
                    "currentRound" to 0L,
                    "usedLetters" to emptyList<String>(),
                    "playerCount" to 1L,
                    "memberUids" to listOf(uid),
                    "blockedUids" to emptyList<String>(),
                    "endReason" to "",
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
            batch.set(
                codeRef,
                mapOf(
                    "code" to code,
                    "roomId" to roomId,
                    "hostUid" to uid,
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
            batch.set(
                playerRef,
                mapOf(
                    "uid" to uid,
                    "nickname" to cleanNick,
                    "hostFlag" to true,
                    "connectionState" to ConnectionStatus.ONLINE.value,
                    "score" to 0L,
                    "lastScoredRound" to 0L,
                    "memberUids" to listOf(uid),
                    "joinedAt" to FieldValue.serverTimestamp(),
                    "lastSeenAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            )
            batch.commit().await()
            Result.success(roomId)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, logPath)
            Result.failure(e)
        }
    }

    suspend fun joinRoom(rawCode: String, nickname: String): Result<String> {
        val code = rawCode.trim().uppercase()
        var logPath = "roomCodes/$code"
        return try {
            val uid = requireUserId()
            val cleanNick = nickname.trim().take(20)
            require(code.matches(Regex("^[A-Z0-9]{6}$"))) { "Invalid 6-character code" }
            require(cleanNick.length >= 2) { "Nickname must be at least 2 characters" }

            val codeSnap = db.collection("roomCodes").document(code).get().await()
            if (!codeSnap.exists()) return Result.failure(JoinRoomError.NotFound)

            val roomId = codeSnap.getString("roomId")
            if (roomId.isNullOrBlank()) return Result.failure(JoinRoomError.NotFound)

            val roomRef = db.collection("rooms").document(roomId)
            logPath = roomRef.path

            db.runTransaction { tx ->
                val roomSnap = tx.get(roomRef)
                if (!roomSnap.exists()) throw JoinRoomError.NotFound

                val room = roomSnap.toObject(Room::class.java) ?: throw JoinRoomError.NotFound
                if (uid in room.blockedUids) throw JoinRoomError.Blocked
                if (uid in room.memberUids) return@runTransaction Unit
                if (room.status != RoomStatus.LOBBY.value) throw JoinRoomError.AlreadyStarted
                if (room.playerCount >= 5L || room.memberUids.size >= 5) throw JoinRoomError.Full

                val existingMembers = room.memberUids
                val newMembers = existingMembers + uid

                // Read all existing player docs BEFORE writing
                val memberRefs = existingMembers.map { mUid ->
                    roomRef.collection("players").document(mUid)
                }
                val memberSnaps = memberRefs.map { tx.get(it) }

                tx.update(
                    roomRef,
                    mapOf(
                        "memberUids" to newMembers,
                        "playerCount" to newMembers.size.toLong(),
                        "updatedAt" to FieldValue.serverTimestamp(),
                    ),
                )

                for (snap in memberSnaps) {
                    if (snap.exists()) {
                        val mUid = snap.id
                        tx.update(
                            snap.reference,
                            mapOf(
                                "memberUids" to newMembers,
                                "hostFlag" to (mUid == room.hostUid),
                                "updatedAt" to FieldValue.serverTimestamp(),
                            ),
                        )
                    }
                }

                val myPlayerRef = roomRef.collection("players").document(uid)
                tx.set(
                    myPlayerRef,
                    mapOf(
                        "uid" to uid,
                        "nickname" to cleanNick,
                        "hostFlag" to (uid == room.hostUid),
                        "connectionState" to ConnectionStatus.ONLINE.value,
                        "score" to 0L,
                        "lastScoredRound" to 0L,
                        "memberUids" to newMembers,
                        "joinedAt" to FieldValue.serverTimestamp(),
                        "lastSeenAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp(),
                    ),
                )
                Unit
            }.await()

            Result.success(roomId)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            if (e !is JoinRoomError) {
                handleFirestoreError(e, OperationType.WRITE, logPath)
            }
            Result.failure(e)
        }
    }

    suspend fun updateHeartbeat(roomId: String): Result<Unit> {
        var docPath = "rooms/$roomId/players"
        return try {
            val uid = requireUserId()
            val playerRef = db.collection("rooms").document(roomId).collection("players").document(uid)
            docPath = playerRef.path
            playerRef.update(
                mapOf(
                    "connectionState" to ConnectionStatus.ONLINE.value,
                    "lastSeenAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp(),
                ),
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docPath)
            Result.failure(e)
        }
    }

    suspend fun leaveRoom(roomId: String): Result<Unit> {
        val roomRef = db.collection("rooms").document(roomId)
        return try {
            val uid = requireUserId()
            db.runTransaction { tx ->
                val roomSnap = tx.get(roomRef)
                if (!roomSnap.exists()) return@runTransaction Unit
                val room = roomSnap.toObject(Room::class.java) ?: return@runTransaction Unit
                if (room.status == RoomStatus.FINISHED.value) return@runTransaction Unit
                if (uid !in room.memberUids) return@runTransaction Unit

                val remaining = room.memberUids.filterNot { it == uid }
                val memberRefs = room.memberUids.map { roomRef.collection("players").document(it) }
                val memberSnaps = memberRefs.map { tx.get(it) }
                val codeRef = db.collection("roomCodes").document(room.code)
                val codeSnap = tx.get(codeRef)

                val newHostUid = if (room.hostUid == uid) {
                    remaining.firstOrNull() ?: room.hostUid
                } else {
                    room.hostUid
                }
                val shouldEnd = room.status == RoomStatus.PLAYING.value && remaining.size < 2

                val roomUpdates = mutableMapOf<String, Any>(
                    "memberUids" to remaining,
                    "playerCount" to remaining.size.toLong(),
                    "hostUid" to newHostUid,
                    "updatedAt" to FieldValue.serverTimestamp(),
                )
                if (shouldEnd) {
                    roomUpdates["status"] = RoomStatus.FINISHED.value
                    roomUpdates["endReason"] = "insufficient_players"
                }

                tx.update(roomRef, roomUpdates)

                if (remaining.isEmpty()) {
                    if (codeSnap.exists()) tx.delete(codeRef)
                } else if (newHostUid != room.hostUid && codeSnap.exists()) {
                    tx.update(
                        codeRef,
                        mapOf(
                            "hostUid" to newHostUid,
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                }

                for (snap in memberSnaps) {
                    if (!snap.exists()) continue
                    if (snap.id == uid) {
                        tx.delete(snap.reference)
                    } else {
                        tx.update(
                            snap.reference,
                            mapOf(
                                "memberUids" to remaining,
                                "hostFlag" to (snap.id == newHostUid),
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
            handleFirestoreError(e, OperationType.WRITE, roomRef.path)
            Result.failure(e)
        }
    }

    suspend fun kickAndBlockPlayer(roomId: String, targetUid: String): Result<Unit> {
        val roomRef = db.collection("rooms").document(roomId)
        return try {
            val hostUid = requireUserId()
            require(targetUid != hostUid) { "Host cannot kick self" }
            db.runTransaction { tx ->
                val roomSnap = tx.get(roomRef)
                val room = roomSnap.toObject(Room::class.java) ?: return@runTransaction Unit
                check(room.hostUid == hostUid) { "Only host can kick players" }
                if (room.status == RoomStatus.FINISHED.value) return@runTransaction Unit
                if (targetUid !in room.memberUids) return@runTransaction Unit

                val remaining = room.memberUids.filterNot { it == targetUid }
                val newBlocked = (room.blockedUids + targetUid).distinct().take(20)
                val memberSnaps = room.memberUids.map { tx.get(roomRef.collection("players").document(it)) }

                val shouldEnd = room.status == RoomStatus.PLAYING.value && remaining.size < 2
                val roomUpdates = mutableMapOf<String, Any>(
                    "memberUids" to remaining,
                    "playerCount" to remaining.size.toLong(),
                    "blockedUids" to newBlocked,
                    "updatedAt" to FieldValue.serverTimestamp(),
                )
                if (shouldEnd) {
                    roomUpdates["status"] = RoomStatus.FINISHED.value
                    roomUpdates["endReason"] = "insufficient_players"
                }

                tx.update(roomRef, roomUpdates)
                for (snap in memberSnaps) {
                    if (!snap.exists()) continue
                    if (snap.id == targetUid) {
                        tx.delete(snap.reference)
                    } else {
                        tx.update(
                            snap.reference,
                            mapOf(
                                "memberUids" to remaining,
                                "hostFlag" to (snap.id == room.hostUid),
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
            handleFirestoreError(e, OperationType.WRITE, roomRef.path)
            Result.failure(e)
        }
    }

    suspend fun cleanupStalePlayers(roomId: String, staleUids: List<String>): Result<Unit> {
        if (staleUids.isEmpty()) return Result.success(Unit)
        val roomRef = db.collection("rooms").document(roomId)
        return try {
            val callerUid = requireUserId()
            db.runTransaction { tx ->
                val roomSnap = tx.get(roomRef)
                val room = roomSnap.toObject(Room::class.java) ?: return@runTransaction Unit
                if (room.status == RoomStatus.FINISHED.value) return@runTransaction Unit
                if (callerUid !in room.memberUids) return@runTransaction Unit

                val toRemove = staleUids.filter { it != callerUid && it in room.memberUids }.toSet()
                if (toRemove.isEmpty()) return@runTransaction Unit

                // Only host can remove non-hosts; any member can take over from a stale host
                if (room.hostUid != callerUid && room.hostUid !in toRemove) {
                    return@runTransaction Unit
                }

                val remaining = room.memberUids.filterNot { it in toRemove }
                if (remaining.isEmpty()) return@runTransaction Unit

                val newHostUid = if (room.hostUid in toRemove) remaining.first() else room.hostUid
                val memberSnaps = room.memberUids.map { tx.get(roomRef.collection("players").document(it)) }
                val codeRef = db.collection("roomCodes").document(room.code)
                val codeSnap = tx.get(codeRef)

                val shouldEnd = room.status == RoomStatus.PLAYING.value && remaining.size < 2
                val roomUpdates = mutableMapOf<String, Any>(
                    "memberUids" to remaining,
                    "playerCount" to remaining.size.toLong(),
                    "hostUid" to newHostUid,
                    "updatedAt" to FieldValue.serverTimestamp(),
                )
                if (shouldEnd) {
                    roomUpdates["status"] = RoomStatus.FINISHED.value
                    roomUpdates["endReason"] = "insufficient_players"
                }

                tx.update(roomRef, roomUpdates)
                if (newHostUid != room.hostUid && codeSnap.exists()) {
                    tx.update(
                        codeRef,
                        mapOf(
                            "hostUid" to newHostUid,
                            "updatedAt" to FieldValue.serverTimestamp(),
                        ),
                    )
                }
                for (snap in memberSnaps) {
                    if (!snap.exists()) continue
                    if (snap.id in toRemove) {
                        tx.delete(snap.reference)
                    } else {
                        tx.update(
                            snap.reference,
                            mapOf(
                                "memberUids" to remaining,
                                "hostFlag" to (snap.id == newHostUid),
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
            handleFirestoreError(e, OperationType.WRITE, roomRef.path)
            Result.failure(e)
        }
    }
}
