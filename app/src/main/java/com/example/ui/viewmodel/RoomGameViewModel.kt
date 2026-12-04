package com.example.ui.viewmodel

import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.data.GameRepository
import com.example.data.RoomRepository
import com.example.domain.AnswerFieldKey
import com.example.domain.GameLanguage
import com.example.domain.Room
import com.example.domain.RoomPlayer
import com.example.domain.RoomStatus
import com.example.domain.RoundAutoValidation
import com.example.domain.RoundDoc
import com.example.domain.RoundStatus
import com.example.domain.RoundValidation
import com.example.domain.SubmissionDoc
import com.example.domain.VoteDoc
import com.google.firebase.firestore.FirebaseFirestoreException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

data class DraftAnswers(
    val country: String = "",
    val animal: String = "",
    val personName: String = "",
    val objectItem: String = "",
)

data class RoundDetailState(
    val mySubmission: SubmissionDoc? = null,
    val revealedSubmissions: List<SubmissionDoc> = emptyList(),
    val votes: List<VoteDoc> = emptyList(),
)

@OptIn(ExperimentalCoroutinesApi::class)
class RoomGameViewModel(
    private val roomRepository: RoomRepository,
    private val gameRepository: GameRepository,
    private val currentUserId: String,
) : ViewModel() {

    private val _activeRoomId = MutableStateFlow<String?>(null)
    val activeRoomId: StateFlow<String?> = _activeRoomId.asStateFlow()

    private val _actionError = MutableStateFlow<String?>(null)
    val actionError: StateFlow<String?> = _actionError.asStateFlow()

    private val _isBusy = MutableStateFlow(false)
    val isBusy: StateFlow<Boolean> = _isBusy.asStateFlow()

    private val _draftAnswers = MutableStateFlow(DraftAnswers())
    val draftAnswers: StateFlow<DraftAnswers> = _draftAnswers.asStateFlow()

    private val _nowMillis = MutableStateFlow(System.currentTimeMillis())
    val nowMillis: StateFlow<Long> = _nowMillis.asStateFlow()

    private val _localRejections = MutableStateFlow<Set<String>>(emptySet())
    val localRejections: StateFlow<Set<String>> = _localRejections.asStateFlow()

    val roomState: StateFlow<UiState<Room?>> = _activeRoomId
        .flatMapLatest { roomId ->
            if (roomId.isNullOrBlank()) {
                flowOf<UiState<Room?>>(UiState.Success(null))
            } else {
                roomRepository.observeRoom(roomId)
                    .map<Room?, UiState<Room?>> { UiState.Success(it) }
                    .unwrapFirestoreErrors("Failed to observe room")
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000L), UiState.Success(null))

    val playersState: StateFlow<UiState<List<RoomPlayer>>> = _activeRoomId
        .flatMapLatest { roomId ->
            if (roomId.isNullOrBlank()) {
                flowOf<UiState<List<RoomPlayer>>>(UiState.Success(emptyList()))
            } else {
                roomRepository.observePlayers(roomId, currentUserId)
                    .map<List<RoomPlayer>, UiState<List<RoomPlayer>>> { UiState.Success(it) }
                    .unwrapFirestoreErrors("Failed to observe players")
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000L), UiState.Success(emptyList()))

    val roundsState: StateFlow<UiState<List<RoundDoc>>> = _activeRoomId
        .flatMapLatest { roomId ->
            if (roomId.isNullOrBlank()) {
                flowOf<UiState<List<RoundDoc>>>(UiState.Success(emptyList()))
            } else {
                gameRepository.observeRounds(roomId, currentUserId)
                    .map<List<RoundDoc>, UiState<List<RoundDoc>>> { UiState.Success(it) }
                    .unwrapFirestoreErrors("Failed to observe rounds")
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000L), UiState.Success(emptyList()))

    val currentRound: StateFlow<RoundDoc?> = combine(roomState, roundsState) { roomUi, roundsUi ->
        val room = (roomUi as? UiState.Success)?.data ?: return@combine null
        val rounds = (roundsUi as? UiState.Success)?.data ?: return@combine null
        if (room.currentRound <= 0L) null
        else rounds.lastOrNull { it.roundNumber == room.currentRound } ?: rounds.lastOrNull()
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000L), null)

    val roundDetailState: StateFlow<RoundDetailState> = combine(
        _activeRoomId,
        currentRound.map { it?.id }.distinctUntilChanged(),
    ) { roomId, roundId -> roomId to roundId }
        .flatMapLatest { (roomId, roundId) ->
            if (roomId.isNullOrBlank() || roundId.isNullOrBlank()) {
                flowOf(RoundDetailState())
            } else {
                combine(
                    gameRepository.observeMySubmission(roomId, roundId, currentUserId)
                        .catch { emitIfNonCancellation(it, null) },
                    gameRepository.observeRevealedSubmissions(roomId, roundId, currentUserId)
                        .catch { emitIfNonCancellation(it, emptyList()) },
                    gameRepository.observeVotes(roomId, roundId, currentUserId)
                        .catch { emitIfNonCancellation(it, emptyList()) },
                ) { mySub, revealed, votes ->
                    RoundDetailState(
                        mySubmission = mySub,
                        revealedSubmissions = revealed,
                        votes = votes,
                    )
                }
            }
        }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000L), RoundDetailState())

    private var lastResetRoundId: String? = null
    private var lastAutoFlushedRoundId: String? = null
    private var lastAutoVotingRoundId: String? = null
    private var lastAutoResolveRoundId: String? = null

    init {
        // Clock ticker for synchronized countdown & voting timers
        viewModelScope.launch {
            while (isActive) {
                _nowMillis.value = System.currentTimeMillis()
                delay(250L)
            }
        }

        // Presence heartbeat & 60s disconnect cleanup
        viewModelScope.launch {
            while (isActive) {
                val roomId = _activeRoomId.value
                val room = (roomState.value as? UiState.Success)?.data
                val players = (playersState.value as? UiState.Success)?.data.orEmpty()
                if (!roomId.isNullOrBlank() && room != null && room.status != RoomStatus.FINISHED.value) {
                    if (currentUserId in room.memberUids) {
                        roomRepository.updateHeartbeat(roomId)
                    }
                    val cutoffMs = System.currentTimeMillis() - 65_000L
                    val staleUids = players.filter { p ->
                        p.uid != currentUserId &&
                            p.lastSeenAt != null &&
                            p.lastSeenAt.toDate().time < cutoffMs
                    }.map { it.uid }
                    if (staleUids.isNotEmpty()) {
                        roomRepository.cleanupStalePlayers(roomId, staleUids)
                    }
                }
                delay(12_000L)
            }
        }

        // Round lifecycle coordinator: reset drafts, auto-flush on lock, advance locked -> voting, resolve voting -> results
        viewModelScope.launch {
            combine(roomState, currentRound, roundDetailState, _nowMillis) { rUi, rnd, detail, now ->
                Quad(rUi, rnd, detail, now)
            }.collect { (roomUi, round, detail, now) ->
                val room = (roomUi as? UiState.Success)?.data ?: return@collect
                if (round == null) return@collect

                if (lastResetRoundId != round.id) {
                    lastResetRoundId = round.id
                    _draftAnswers.value = DraftAnswers()
                    _localRejections.value = emptySet()
                }

                // Auto-flush own answers as soon as someone locks the round
                if (round.status != RoundStatus.ACTIVE.value &&
                    lastAutoFlushedRoundId != round.id &&
                    detail.mySubmission?.revealed != true
                ) {
                    lastAutoFlushedRoundId = round.id
                    val drafts = _draftAnswers.value
                    val auto = RoundValidation.validateAllFields(
                        country = drafts.country,
                        animal = drafts.animal,
                        personName = drafts.personName,
                        objectItem = drafts.objectItem,
                        targetLetter = round.letter,
                        language = room.parsedLanguage,
                    )
                    gameRepository.flushAnswersOnLock(
                        roomId = room.id,
                        roundId = round.id,
                        memberUids = room.memberUids,
                        country = drafts.country,
                        animal = drafts.animal,
                        personName = drafts.personName,
                        objectItem = drafts.objectItem,
                        autoValid = auto.allValid,
                        countryValid = auto.countryValid,
                    )
                }

                // Move locked -> voting after ~1.8s so peers flush cleanly
                if (round.status == RoundStatus.LOCKED.value && lastAutoVotingRoundId != round.id) {
                    val lockedMs = round.lockedAt?.toDate()?.time ?: now
                    val waitMs = if (room.hostUid == currentUserId) 1800L else 3500L
                    if (now - lockedMs >= waitMs) {
                        lastAutoVotingRoundId = round.id
                        gameRepository.startVoting(room.id, round.id)
                    }
                }

                // Auto-resolve voting -> results when voting timer expires
                if (round.status == RoundStatus.VOTING.value && lastAutoResolveRoundId != round.id) {
                    val voteStartMs = round.votingStartedAt?.toDate()?.time ?: now
                    val totalWaitMs = round.votingSeconds * 1000L + if (room.hostUid == currentUserId) 400L else 2200L
                    if (now - voteStartMs >= totalWaitMs) {
                        lastAutoResolveRoundId = round.id
                        val players = (playersState.value as? UiState.Success)?.data.orEmpty()
                        gameRepository.resolveRoundResults(
                            roomId = room.id,
                            roundId = round.id,
                            roundNumber = round.roundNumber,
                            targetLetter = round.letter,
                            language = room.parsedLanguage,
                            activePlayerCount = maxOf(players.size, room.playerCount.toInt()),
                        )
                    }
                }
            }
        }
    }

    fun clearError() {
        _actionError.value = null
    }

    fun setActiveRoom(roomId: String?) {
        _activeRoomId.value = roomId
        _actionError.value = null
        if (roomId == null) {
            lastResetRoundId = null
            lastAutoFlushedRoundId = null
            lastAutoVotingRoundId = null
            lastAutoResolveRoundId = null
            _draftAnswers.value = DraftAnswers()
            _localRejections.value = emptySet()
        }
    }

    fun createRoom(
        nickname: String,
        gameLanguage: GameLanguage,
        totalRounds: Int,
        includeHardLetters: Boolean,
        onCreated: (String) -> Unit,
    ) {
        viewModelScope.launch {
            _isBusy.value = true
            _actionError.value = null
            val res = roomRepository.createRoom(nickname, gameLanguage, totalRounds, includeHardLetters)
            res.onSuccess { roomId ->
                setActiveRoom(roomId)
                onCreated(roomId)
            }.onFailure { err ->
                _actionError.value = err.localizedMessage ?: "Could not create room"
            }
            _isBusy.value = false
        }
    }

    fun createAndStartSoloPreview(
        nickname: String,
        gameLanguage: GameLanguage,
        totalRounds: Int,
        includeHardLetters: Boolean,
        onEnteredRoom: (String) -> Unit,
    ) {
        viewModelScope.launch {
            _isBusy.value = true
            _actionError.value = null
            val createRes = roomRepository.createRoom(nickname, gameLanguage, totalRounds, includeHardLetters)
            createRes.onSuccess { roomId ->
                setActiveRoom(roomId)
                val startRes = gameRepository.startNextRound(roomId = roomId, allowSoloPreview = true)
                startRes.onFailure { err ->
                    _actionError.value = err.localizedMessage ?: "Failed to start solo preview"
                }
                onEnteredRoom(roomId)
            }.onFailure { err ->
                _actionError.value = err.localizedMessage ?: "Could not create room"
            }
            _isBusy.value = false
        }
    }

    fun joinRoom(
        code: String,
        nickname: String,
        onJoined: (String) -> Unit,
        onFailure: (Throwable) -> Unit,
    ) {
        viewModelScope.launch {
            _isBusy.value = true
            _actionError.value = null
            val res = roomRepository.joinRoom(code, nickname)
            res.onSuccess { roomId ->
                setActiveRoom(roomId)
                onJoined(roomId)
            }.onFailure { err ->
                onFailure(err)
            }
            _isBusy.value = false
        }
    }

    fun startGameOrNextRound(allowSolo: Boolean = false) {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        viewModelScope.launch {
            _isBusy.value = true
            _actionError.value = null
            val res = gameRepository.startNextRound(
                roomId = room.id,
                allowSoloPreview = allowSolo || room.playerCount == 1L,
            )
            res.onFailure { err ->
                _actionError.value = err.localizedMessage ?: "Failed to start round"
            }
            _isBusy.value = false
        }
    }

    fun updateDraft(transform: (DraftAnswers) -> DraftAnswers) {
        _draftAnswers.value = transform(_draftAnswers.value)
    }

    fun currentAutoValidation(round: RoundDoc?, room: Room?): RoundAutoValidation? {
        if (round == null || room == null) return null
        val d = _draftAnswers.value
        return RoundValidation.validateAllFields(
            country = d.country,
            animal = d.animal,
            personName = d.personName,
            objectItem = d.objectItem,
            targetLetter = round.letter,
            language = room.parsedLanguage,
        )
    }

    fun submitFinish(onSuccess: () -> Unit) {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        val round = currentRound.value ?: return
        val d = _draftAnswers.value
        val auto = RoundValidation.validateAllFields(
            country = d.country,
            animal = d.animal,
            personName = d.personName,
            objectItem = d.objectItem,
            targetLetter = round.letter,
            language = room.parsedLanguage,
        )
        if (!auto.allValid) return

        viewModelScope.launch {
            _isBusy.value = true
            _actionError.value = null
            val res = gameRepository.finishRound(
                roomId = room.id,
                roundId = round.id,
                memberUids = room.memberUids,
                country = d.country,
                animal = d.animal,
                personName = d.personName,
                objectItem = d.objectItem,
                autoValid = auto.allValid,
                countryValid = auto.countryValid,
            )
            res.onSuccess { onSuccess() }
                .onFailure { err -> _actionError.value = err.localizedMessage ?: "Failed to lock round" }
            _isBusy.value = false
        }
    }

    fun proceedToVotingNow() {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        val round = currentRound.value ?: return
        viewModelScope.launch {
            gameRepository.startVoting(room.id, round.id)
        }
    }

    fun toggleRejection(targetUid: String, field: AnswerFieldKey) {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        val round = currentRound.value ?: return
        if (targetUid == currentUserId || round.status != RoundStatus.VOTING.value) return

        val key = RoundValidation.voteKey(targetUid, field)
        val updated = _localRejections.value.toMutableSet().apply {
            if (!add(key)) remove(key)
        }
        _localRejections.value = updated

        viewModelScope.launch {
            gameRepository.submitVotes(room.id, round.id, room.memberUids, updated)
        }
    }

    fun resolveVotingNow() {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        val round = currentRound.value ?: return
        val players = (playersState.value as? UiState.Success)?.data.orEmpty()
        viewModelScope.launch {
            _isBusy.value = true
            val res = gameRepository.resolveRoundResults(
                roomId = room.id,
                roundId = round.id,
                roundNumber = round.roundNumber,
                targetLetter = round.letter,
                language = room.parsedLanguage,
                activePlayerCount = maxOf(players.size, room.playerCount.toInt()),
            )
            res.onFailure { err ->
                _actionError.value = err.localizedMessage ?: "Failed to resolve round"
            }
            _isBusy.value = false
        }
    }

    fun finishGameNow() {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        viewModelScope.launch {
            _isBusy.value = true
            gameRepository.finishGame(room.id, "completed")
            _isBusy.value = false
        }
    }

    fun kickPlayer(targetUid: String) {
        val room = (roomState.value as? UiState.Success)?.data ?: return
        viewModelScope.launch {
            roomRepository.kickAndBlockPlayer(room.id, targetUid)
        }
    }

    fun leaveActiveRoom(onLeft: () -> Unit) {
        val roomId = _activeRoomId.value
        val room = (roomState.value as? UiState.Success)?.data
        viewModelScope.launch {
            if (!roomId.isNullOrBlank() && room != null && room.status != RoomStatus.FINISHED.value) {
                roomRepository.leaveRoom(roomId)
            }
            setActiveRoom(null)
            onLeft()
        }
    }

    fun playAgain(nickname: String, onReadyInNewRoom: () -> Unit, onNonHostFallback: () -> Unit) {
        val room = (roomState.value as? UiState.Success)?.data
        if (room != null && room.hostUid == currentUserId) {
            createRoom(
                nickname = nickname,
                gameLanguage = room.parsedLanguage,
                totalRounds = room.totalRounds.toInt(),
                includeHardLetters = room.includeHardLetters,
                onCreated = { onReadyInNewRoom() },
            )
        } else {
            setActiveRoom(null)
            onNonHostFallback()
        }
    }

    private fun <T> Flow<UiState<T>>.unwrapFirestoreErrors(fallbackMsg: String): Flow<UiState<T>> =
        catch { error ->
            val firestoreError = generateSequence(error) { it.cause }
                .filterIsInstance<FirebaseFirestoreException>()
                .firstOrNull()
            if (firestoreError == null && error is CancellationException) throw error
            val rootError = firestoreError ?: error
            Log.w(TAG, fallbackMsg, rootError)
            emit(UiState.Error(rootError.message ?: fallbackMsg))
        }

    private suspend fun <T> kotlinx.coroutines.flow.FlowCollector<T>.emitIfNonCancellation(
        error: Throwable,
        fallback: T,
    ) {
        val firestoreError = generateSequence(error) { it.cause }
            .filterIsInstance<FirebaseFirestoreException>()
            .firstOrNull()
        if (firestoreError == null && error is CancellationException) throw error
        Log.w(TAG, "Stream warning", firestoreError ?: error)
        emit(fallback)
    }

    private data class Quad<A, B, C, D>(val a: A, val b: B, val c: C, val d: D)

    private companion object {
        const val TAG = "RoomGameVM"
    }
}
