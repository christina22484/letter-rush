package com.example.ui

import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import android.content.res.Resources
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import androidx.credentials.CredentialManager
import androidx.lifecycle.ViewModelProvider.AndroidViewModelFactory.Companion.APPLICATION_KEY
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.example.R
import com.example.data.GameRepository
import com.example.data.JoinRoomError
import com.example.data.ModerationRepository
import com.example.data.PreferencesRepository
import com.example.data.RoomRepository
import com.example.data.UserPrefsState
import com.example.data.UserRepository
import com.example.domain.RoomStatus
import com.example.domain.RoundAutoValidation
import com.example.domain.RoundStatus
import com.example.domain.RoundValidation
import com.example.domain.UserProfile
import com.example.ui.auth.AuthScreen
import com.example.ui.auth.ProfileSetupScreen
import com.example.ui.auth.authStateFlow
import com.example.ui.auth.findActivity
import com.example.ui.auth.signOutSafely
import com.example.ui.components.ErrorStateView
import com.example.ui.components.LoadingStateView
import com.example.ui.screens.CreateRoomScreen
import com.example.ui.screens.FinalResultsScreen
import com.example.ui.screens.GameScreen
import com.example.ui.screens.HomeScreen
import com.example.ui.screens.JoinRoomScreen
import com.example.ui.screens.LobbyScreen
import com.example.ui.screens.RoundResultsScreen
import com.example.ui.screens.SettingsScreen
import com.example.ui.screens.VotingScreen
import com.example.ui.theme.LetterRushTheme
import com.example.ui.viewmodel.AppSessionViewModel
import com.example.ui.viewmodel.RoomGameViewModel
import com.example.ui.viewmodel.UiState
import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.auth
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.launch
import java.util.Locale

object ScreenRoutes {
    const val HOME = "home"
    const val CREATE_ROOM = "create_room"
    const val JOIN_ROOM = "join_room"
    const val ROOM = "room"
    const val SETTINGS = "settings"
}

private class LocalizedContextWrapper(
    base: Context,
    private val localizedContext: Context,
) : ContextWrapper(base) {
    override fun getResources(): Resources = localizedContext.resources
}

@Composable
fun AppRoot(
    preferencesRepository: PreferencesRepository,
    pendingJoinCode: String? = null,
    onJoinCodeConsumed: () -> Unit = {},
    auth: FirebaseAuth = Firebase.auth,
) {
    val prefs by preferencesRepository.preferencesFlow.collectAsStateWithLifecycle(
        initialValue = UserPrefsState(),
    )
    val scope = rememberCoroutineScope()

    val baseContext = LocalContext.current
    val resolvedLocaleCode = remember(prefs.uiLocale) {
        when (prefs.uiLocale) {
            "ar" -> "ar"
            "en" -> "en"
            else -> if (Locale.getDefault().language == "ar") "ar" else "en"
        }
    }
    val layoutDirection = if (resolvedLocaleCode == "ar") LayoutDirection.Rtl else LayoutDirection.Ltr
    val wrappedContext = remember(baseContext, resolvedLocaleCode) {
        val locale = Locale.forLanguageTag(resolvedLocaleCode)
        val config = Configuration(baseContext.resources.configuration)
        config.setLocale(locale)
        config.setLayoutDirection(locale)
        val localized = baseContext.createConfigurationContext(config)
        LocalizedContextWrapper(baseContext, localized)
    }

    CompositionLocalProvider(
        LocalContext provides wrappedContext,
        LocalLayoutDirection provides layoutDirection,
    ) {
        LetterRushTheme(themePreference = prefs.themePreference) {
            val currentUser by auth.authStateFlow().collectAsStateWithLifecycle(
                initialValue = auth.currentUser,
            )
            val user = currentUser
            if (user == null) {
                AuthScreen(
                    uiLocale = resolvedLocaleCode,
                    onUiLocaleChange = { code ->
                        scope.launch { preferencesRepository.setUiLocale(code) }
                    },
                    onAuthSuccess = {},
                )
            } else {
                key(user.uid) {
                    AuthenticatedApp(
                        currentUserId = user.uid,
                        defaultDisplayName = user.displayName.orEmpty().ifBlank { prefs.cachedNickname },
                        uiLocale = resolvedLocaleCode,
                        prefs = prefs,
                        preferencesRepository = preferencesRepository,
                        pendingJoinCode = pendingJoinCode,
                        onJoinCodeConsumed = onJoinCodeConsumed,
                    )
                }
            }
        }
    }
}

@Composable
private fun AuthenticatedApp(
    currentUserId: String,
    defaultDisplayName: String,
    uiLocale: String,
    prefs: UserPrefsState,
    preferencesRepository: PreferencesRepository,
    pendingJoinCode: String?,
    onJoinCodeConsumed: () -> Unit,
) {
    val context = LocalContext.current
    val activityContext = remember(context) { context.findActivity() ?: context }
    val scope = rememberCoroutineScope()
    val credentialManager = remember(activityContext) { CredentialManager.create(activityContext) }

    val sessionVm: AppSessionViewModel = viewModel(
        key = "session_$currentUserId",
        factory = viewModelFactory {
            initializer {
                val app = checkNotNull(this[APPLICATION_KEY])
                val db = FirebaseFirestore.getInstance(app.getString(R.string.firestore_database_id))
                AppSessionViewModel(
                    userRepository = UserRepository(db),
                    preferencesRepository = preferencesRepository,
                    moderationRepository = ModerationRepository(db),
                    currentUserId = currentUserId,
                )
            }
        },
    )

    val gameVm: RoomGameViewModel = viewModel(
        key = "game_$currentUserId",
        factory = viewModelFactory {
            initializer {
                val app = checkNotNull(this[APPLICATION_KEY])
                val db = FirebaseFirestore.getInstance(app.getString(R.string.firestore_database_id))
                RoomGameViewModel(
                    roomRepository = RoomRepository(db),
                    gameRepository = GameRepository(db),
                    currentUserId = currentUserId,
                )
            }
        },
    )

    val profileState by sessionVm.profileState.collectAsStateWithLifecycle()
    val isSavingProfile by sessionVm.isSavingProfile.collectAsStateWithLifecycle()
    val profileError by sessionVm.profileError.collectAsStateWithLifecycle()

    when (val pState = profileState) {
        is UiState.Loading -> LoadingStateView()
        is UiState.Error -> ErrorStateView(
            message = pState.message,
            onRetry = {
                signOutSafely(credentialManager, scope)
            },
        )
        is UiState.Success<UserProfile?> -> {
            val profile = pState.data
            if (profile == null || !profile.ageConfirmed) {
                ProfileSetupScreen(
                    defaultNickname = defaultDisplayName,
                    uiLocale = uiLocale,
                    isSaving = isSavingProfile,
                    externalError = profileError,
                    onSaveProfile = { nickname, ageOk ->
                        sessionVm.saveProfile(nickname, uiLocale, ageOk)
                    },
                    onSignOut = { signOutSafely(credentialManager, scope) },
                )
            } else {
                MainNavHost(
                    currentUserId = currentUserId,
                    nickname = profile.nickname,
                    uiLocale = uiLocale,
                    prefs = prefs,
                    preferencesRepository = preferencesRepository,
                    sessionVm = sessionVm,
                    gameVm = gameVm,
                    credentialManager = credentialManager,
                    pendingJoinCode = pendingJoinCode,
                    onJoinCodeConsumed = onJoinCodeConsumed,
                )
            }
        }
    }
}

@Composable
private fun MainNavHost(
    currentUserId: String,
    nickname: String,
    uiLocale: String,
    prefs: UserPrefsState,
    preferencesRepository: PreferencesRepository,
    sessionVm: AppSessionViewModel,
    gameVm: RoomGameViewModel,
    credentialManager: CredentialManager,
    pendingJoinCode: String?,
    onJoinCodeConsumed: () -> Unit,
) {
    val navController = rememberNavController()
    val scope = rememberCoroutineScope()
    var prefilledJoinCode by remember { mutableStateOf("") }

    LaunchedEffect(pendingJoinCode) {
        if (!pendingJoinCode.isNullOrBlank()) {
            prefilledJoinCode = pendingJoinCode
            onJoinCodeConsumed()
            if (navController.currentDestination?.route != ScreenRoutes.JOIN_ROOM) {
                navController.navigate(ScreenRoutes.JOIN_ROOM) {
                    launchSingleTop = true
                }
            }
        }
    }

    val isBusy by gameVm.isBusy.collectAsStateWithLifecycle()
    val actionError by gameVm.actionError.collectAsStateWithLifecycle()
    val roomUi by gameVm.roomState.collectAsStateWithLifecycle()
    val playersUi by gameVm.playersState.collectAsStateWithLifecycle()
    val currentRound by gameVm.currentRound.collectAsStateWithLifecycle()
    val roundDetail by gameVm.roundDetailState.collectAsStateWithLifecycle()
    val drafts by gameVm.draftAnswers.collectAsStateWithLifecycle()
    val nowMillis by gameVm.nowMillis.collectAsStateWithLifecycle()
    val localRejections by gameVm.localRejections.collectAsStateWithLifecycle()

    var joinErrorMsg by remember { mutableStateOf<String?>(null) }
    val errNotFound = stringResource(R.string.join_room_error_not_found)
    val errFull = stringResource(R.string.join_room_error_full)
    val errStarted = stringResource(R.string.join_room_error_started)
    val errBlocked = stringResource(R.string.join_room_error_blocked)
    val errGeneric = stringResource(R.string.common_error_generic)

    NavHost(
        navController = navController,
        startDestination = ScreenRoutes.HOME,
    ) {
        composable(ScreenRoutes.HOME) {
            HomeScreen(
                nickname = nickname,
                onCreateRoomClick = {
                    gameVm.clearError()
                    navController.navigate(ScreenRoutes.CREATE_ROOM)
                },
                onJoinRoomClick = {
                    joinErrorMsg = null
                    gameVm.clearError()
                    navController.navigate(ScreenRoutes.JOIN_ROOM)
                },
                onSettingsClick = {
                    navController.navigate(ScreenRoutes.SETTINGS)
                },
                onSignOutClick = {
                    signOutSafely(
                        credentialManager = credentialManager,
                        scope = scope,
                        beforeSignOut = {
                            gameVm.setActiveRoom(null)
                        },
                    )
                },
            )
        }

        composable(ScreenRoutes.CREATE_ROOM) {
            CreateRoomScreen(
                isBusy = isBusy,
                errorMessage = actionError,
                onBack = { navController.popBackStack() },
                onCreateRoom = { lang, rounds, includeHard ->
                    gameVm.createRoom(
                        nickname = nickname,
                        gameLanguage = lang,
                        totalRounds = rounds,
                        includeHardLetters = includeHard,
                        onCreated = {
                            navController.navigate(ScreenRoutes.ROOM) {
                                popUpTo(ScreenRoutes.HOME)
                            }
                        },
                    )
                },
                onPreviewSolo = { lang, rounds, includeHard ->
                    gameVm.createAndStartSoloPreview(
                        nickname = nickname,
                        gameLanguage = lang,
                        totalRounds = rounds,
                        includeHardLetters = includeHard,
                        onEnteredRoom = {
                            navController.navigate(ScreenRoutes.ROOM) {
                                popUpTo(ScreenRoutes.HOME)
                            }
                        },
                    )
                },
            )
        }

        composable(ScreenRoutes.JOIN_ROOM) {
            JoinRoomScreen(
                initialCode = prefilledJoinCode,
                isBusy = isBusy,
                errorMessage = joinErrorMsg,
                onBack = { navController.popBackStack() },
                onJoinRoom = { code ->
                    joinErrorMsg = null
                    gameVm.joinRoom(
                        code = code,
                        nickname = nickname,
                        onJoined = {
                            navController.navigate(ScreenRoutes.ROOM) {
                                popUpTo(ScreenRoutes.HOME)
                            }
                        },
                        onFailure = { err ->
                            joinErrorMsg = when (err) {
                                is JoinRoomError.NotFound -> errNotFound
                                is JoinRoomError.Full -> errFull
                                is JoinRoomError.AlreadyStarted -> errStarted
                                is JoinRoomError.Blocked -> errBlocked
                                else -> errGeneric
                            }
                        },
                    )
                },
            )
        }

        composable(ScreenRoutes.ROOM) {
            when (val rState = roomUi) {
                is UiState.Loading -> LoadingStateView()
                is UiState.Error -> ErrorStateView(
                    message = rState.message,
                    onRetry = {
                        gameVm.setActiveRoom(null)
                        navController.popBackStack(ScreenRoutes.HOME, inclusive = false)
                    },
                )
                is UiState.Success -> {
                    val room = rState.data
                    val players = (playersUi as? UiState.Success)?.data.orEmpty()
                    if (room == null || (room.parsedStatus != RoomStatus.FINISHED && currentUserId !in room.memberUids)) {
                        ErrorStateView(
                            message = errBlocked,
                            onRetry = {
                                gameVm.setActiveRoom(null)
                                navController.popBackStack(ScreenRoutes.HOME, inclusive = false)
                            },
                        )
                    } else {
                        when (room.parsedStatus) {
                            RoomStatus.LOBBY -> {
                                LobbyScreen(
                                    room = room,
                                    players = players,
                                    currentUserId = currentUserId,
                                    isBusy = isBusy,
                                    errorMessage = actionError,
                                    onStartGame = { gameVm.startGameOrNextRound(allowSolo = false) },
                                    onStartSoloPreview = { gameVm.startGameOrNextRound(allowSolo = true) },
                                    onLeaveRoom = {
                                        gameVm.leaveActiveRoom {
                                            navController.popBackStack(ScreenRoutes.HOME, inclusive = false)
                                        }
                                    },
                                    onKickPlayer = { targetUid -> gameVm.kickPlayer(targetUid) },
                                    onReportPlayer = { uid, reason, excerpt ->
                                        sessionVm.submitReport(uid, room.id, 0, reason, excerpt) {}
                                    },
                                )
                            }
                            RoomStatus.PLAYING -> {
                                val round = currentRound
                                if (round == null) {
                                    LoadingStateView()
                                } else {
                                    when (round.parsedStatus) {
                                        RoundStatus.ACTIVE, RoundStatus.LOCKED -> {
                                            val validation: RoundAutoValidation = remember(drafts, round.letter, room.gameLanguage) {
                                                RoundValidation.validateAllFields(
                                                    country = drafts.country,
                                                    animal = drafts.animal,
                                                    personName = drafts.personName,
                                                    objectItem = drafts.objectItem,
                                                    targetLetter = round.letter,
                                                    language = room.parsedLanguage,
                                                )
                                            }
                                            GameScreen(
                                                room = room,
                                                round = round,
                                                drafts = drafts,
                                                validation = validation,
                                                nowMillis = nowMillis,
                                                soundEnabled = prefs.soundEnabled,
                                                isBusy = isBusy,
                                                errorMessage = actionError,
                                                onDraftChange = gameVm::updateDraft,
                                                onFinishRound = { gameVm.submitFinish {} },
                                                onProceedToVoting = { gameVm.proceedToVotingNow() },
                                                onLeaveRoom = {
                                                    gameVm.leaveActiveRoom {
                                                        navController.popBackStack(ScreenRoutes.HOME, inclusive = false)
                                                    }
                                                },
                                            )
                                        }
                                        RoundStatus.VOTING -> {
                                            VotingScreen(
                                                room = room,
                                                round = round,
                                                players = players,
                                                submissions = roundDetail.revealedSubmissions,
                                                localRejections = localRejections,
                                                currentUserId = currentUserId,
                                                nowMillis = nowMillis,
                                                isBusy = isBusy,
                                                onToggleRejection = gameVm::toggleRejection,
                                                onTallyNow = { gameVm.resolveVotingNow() },
                                                onReportPlayer = { uid, reason, excerpt ->
                                                    sessionVm.submitReport(
                                                        uid,
                                                        room.id,
                                                        round.roundNumber.toInt(),
                                                        reason,
                                                        excerpt,
                                                    ) {}
                                                },
                                            )
                                        }
                                        RoundStatus.RESULTS -> {
                                            RoundResultsScreen(
                                                room = room,
                                                round = round,
                                                players = players,
                                                submissions = roundDetail.revealedSubmissions,
                                                votes = roundDetail.votes,
                                                currentUserId = currentUserId,
                                                soundEnabled = prefs.soundEnabled,
                                                isBusy = isBusy,
                                                onNextRound = { gameVm.startGameOrNextRound() },
                                                onFinishGame = { gameVm.finishGameNow() },
                                            )
                                        }
                                    }
                                }
                            }
                            RoomStatus.FINISHED -> {
                                FinalResultsScreen(
                                    room = room,
                                    players = players,
                                    isBusy = isBusy,
                                    onPlayAgain = {
                                        gameVm.playAgain(
                                            nickname = nickname,
                                            onReadyInNewRoom = { /* Already observing new roomId on ROOM route */ },
                                            onNonHostFallback = {
                                                navController.navigate(ScreenRoutes.JOIN_ROOM) {
                                                    popUpTo(ScreenRoutes.HOME)
                                                }
                                            },
                                        )
                                    },
                                    onLeaveToHome = {
                                        gameVm.setActiveRoom(null)
                                        navController.popBackStack(ScreenRoutes.HOME, inclusive = false)
                                    },
                                )
                            }
                        }
                    }
                }
            }
        }

        composable(ScreenRoutes.SETTINGS) {
            SettingsScreen(
                uiLocale = uiLocale,
                themePreference = prefs.themePreference,
                soundEnabled = prefs.soundEnabled,
                onUiLocaleChange = { code -> sessionVm.setUiLocale(code) },
                onThemeChange = { theme ->
                    scope.launch { preferencesRepository.setThemePreference(theme) }
                },
                onSoundEnabledChange = { enabled ->
                    scope.launch { preferencesRepository.setSoundEnabled(enabled) }
                },
                onDeleteMyData = {
                    signOutSafely(
                        credentialManager = credentialManager,
                        scope = scope,
                        beforeSignOut = {
                            gameVm.setActiveRoom(null)
                            sessionVm.deleteProfileAndPrefs()
                        },
                    )
                },
                onBack = { navController.popBackStack() },
            )
        }
    }
}
