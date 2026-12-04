package com.example.data

import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.auth
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.tasks.await

class ModerationRepository(
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth,
) {

    private fun requireUserId(): String =
        auth.currentUser?.uid
            ?: throw IllegalStateException("User must be signed in with Google before submitting reports.")

    suspend fun submitReport(
        reportedUid: String,
        roomId: String,
        roundNumber: Int,
        reason: String,
        contentExcerpt: String,
    ): Result<Unit> {
        val docRef = db.collection("reports").document()
        return try {
            val reporterUid = requireUserId()
            require(reportedUid.isNotBlank() && reportedUid != reporterUid) {
                "Invalid reported user"
            }
            require(roomId.isNotBlank()) { "Room ID cannot be blank" }
            val cleanReason = reason.trim().take(120)
            require(cleanReason.length >= 3) { "Reason must be at least 3 characters" }
            val cleanExcerpt = contentExcerpt.trim().take(160)

            val payload = mapOf(
                "reporterUid" to reporterUid,
                "reportedUid" to reportedUid,
                "roomId" to roomId,
                "roundNumber" to roundNumber.coerceIn(0, 20),
                "reason" to cleanReason,
                "contentExcerpt" to cleanExcerpt,
                "createdAt" to FieldValue.serverTimestamp(),
            )
            docRef.set(payload).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, docRef.path)
            Result.failure(e)
        }
    }
}
