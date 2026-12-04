package com.example.ui.viewmodel

import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.example.data.ModerationRepository
import com.example.data.PreferencesRepository
import com.example.data.UserRepository
import com.example.domain.UserProfile
import com.google.firebase.firestore.FirebaseFirestoreException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

sealed interface UiState<out T> {
    data object Loading : UiState<Nothing>
    data class Success<T>(val data: T) : UiState<T>
    data class Error(val message: String) : UiState<Nothing>
}

class AppSessionViewModel(
    private val userRepository: UserRepository,
    private val preferencesRepository: PreferencesRepository,
    private val moderationRepository: ModerationRepository,
    private val currentUserId: String,
) : ViewModel() {

    val profileState: StateFlow<UiState<UserProfile?>> =
        userRepository.observeProfile(currentUserId)
            .map<UserProfile?, UiState<UserProfile?>> { UiState.Success(it) }
            .catch { error ->
                val firestoreError = generateSequence(error) { it.cause }
                    .filterIsInstance<FirebaseFirestoreException>()
                    .firstOrNull()
                if (firestoreError == null && error is CancellationException) throw error
                val rootError = firestoreError ?: error
                Log.w(TAG, "Error observing profile", rootError)
                emit(UiState.Error(rootError.message ?: "Failed to load profile"))
            }
            .stateIn(
                scope = viewModelScope,
                started = SharingStarted.WhileSubscribed(5000L),
                initialValue = UiState.Loading,
            )

    private val _isSavingProfile = MutableStateFlow(false)
    val isSavingProfile: StateFlow<Boolean> = _isSavingProfile.asStateFlow()

    private val _profileError = MutableStateFlow<String?>(null)
    val profileError: StateFlow<String?> = _profileError.asStateFlow()

    fun saveProfile(nickname: String, preferredUiLocale: String, ageConfirmed: Boolean) {
        viewModelScope.launch {
            _isSavingProfile.value = true
            _profileError.value = null
            val locale = if (preferredUiLocale == "ar") "ar" else "en"
            val result = userRepository.saveProfile(nickname, locale, ageConfirmed)
            result.onSuccess {
                preferencesRepository.setOnboardingCache(nickname.trim(), ageConfirmed)
            }.onFailure { err ->
                _profileError.value = err.localizedMessage ?: "Failed to save profile"
            }
            _isSavingProfile.value = false
        }
    }

    fun setUiLocale(locale: String) {
        viewModelScope.launch {
            preferencesRepository.setUiLocale(locale)
            val current = (profileState.value as? UiState.Success)?.data
            if (current != null && locale in listOf("en", "ar")) {
                userRepository.saveProfile(current.nickname, locale, current.ageConfirmed)
            }
        }
    }

    fun submitReport(
        reportedUid: String,
        roomId: String,
        roundNumber: Int,
        reason: String,
        contentExcerpt: String,
        onResult: (Boolean) -> Unit,
    ) {
        viewModelScope.launch {
            val res = moderationRepository.submitReport(
                reportedUid = reportedUid,
                roomId = roomId,
                roundNumber = roundNumber,
                reason = reason,
                contentExcerpt = contentExcerpt,
            )
            onResult(res.isSuccess)
        }
    }

    suspend fun deleteProfileAndPrefs(): Result<Unit> {
        val res = userRepository.deleteProfile()
        if (res.isSuccess) {
            preferencesRepository.clearAll()
        }
        return res
    }

    private companion object {
        const val TAG = "AppSessionVM"
    }
}
