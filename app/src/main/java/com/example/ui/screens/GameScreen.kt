package com.example.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Pets
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.example.R
import com.example.domain.FieldCheckStatus
import com.example.domain.Room
import com.example.domain.RoundAutoValidation
import com.example.domain.RoundDoc
import com.example.domain.RoundStatus
import com.example.ui.components.SoundEffectsPlayer
import com.example.ui.theme.GoldTile
import com.example.ui.theme.OnGoldTile
import com.example.ui.viewmodel.DraftAnswers
import kotlin.math.ceil

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GameScreen(
    room: Room,
    round: RoundDoc,
    drafts: DraftAnswers,
    validation: RoundAutoValidation,
    nowMillis: Long,
    soundEnabled: Boolean,
    isBusy: Boolean,
    errorMessage: String?,
    onDraftChange: ((DraftAnswers) -> DraftAnswers) -> Unit,
    onFinishRound: () -> Unit,
    onProceedToVoting: () -> Unit,
    onLeaveRoom: () -> Unit,
) {
    var showLeaveConfirm by remember { mutableStateOf(false) }
    BackHandler { showLeaveConfirm = true }

    val haptics = LocalHapticFeedback.current
    val startedAtMs = round.startedAt?.toDate()?.time ?: nowMillis
    val countdownTotalMs = round.countdownSeconds * 1000L
    val elapsedMs = (nowMillis - startedAtMs).coerceAtLeast(0L)
    val inCountdown = round.parsedStatus == RoundStatus.ACTIVE && elapsedMs < countdownTotalMs
    val countdownNumber = if (inCountdown) {
        ceil((countdownTotalMs - elapsedMs) / 1000.0).toInt().coerceIn(1, 3)
    } else 0

    var lastBeepNumber by remember(round.id) { mutableIntStateOf(0) }
    LaunchedEffect(countdownNumber) {
        if (countdownNumber in 1..3 && countdownNumber != lastBeepNumber) {
            lastBeepNumber = countdownNumber
            SoundEffectsPlayer.playTick(soundEnabled)
        }
    }

    var playedLockCue by remember(round.id) { mutableStateOf(false) }
    LaunchedEffect(round.status) {
        if (round.parsedStatus == RoundStatus.LOCKED && !playedLockCue) {
            playedLockCue = true
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            SoundEffectsPlayer.playFinishLock(soundEnabled)
        }
    }

    val inputsEnabled = !inCountdown && round.parsedStatus == RoundStatus.ACTIVE && !isBusy

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        stringResource(
                            R.string.game_round_badge,
                            round.roundNumber.toInt(),
                            room.totalRounds.toInt(),
                        )
                    )
                },
                actions = {
                    IconButton(
                        onClick = { showLeaveConfirm = true },
                        modifier = Modifier.testTag("game_leave_button"),
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Filled.ExitToApp,
                            contentDescription = stringResource(R.string.lobby_leave_room),
                        )
                    }
                },
            )
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .imePadding(),
            contentAlignment = Alignment.TopCenter,
        ) {
            if (inCountdown) {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Card(
                        modifier = Modifier
                            .widthIn(max = 380.dp)
                            .padding(24.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                        elevation = CardDefaults.cardElevation(defaultElevation = 4.dp),
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(32.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Text(
                                text = stringResource(R.string.game_countdown_title),
                                style = MaterialTheme.typography.headlineMedium,
                            )
                            Text(
                                text = stringResource(R.string.game_countdown_subtitle),
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Surface(
                                color = GoldTile,
                                contentColor = OnGoldTile,
                                shape = RoundedCornerShape(28.dp),
                            ) {
                                Text(
                                    text = countdownNumber.toString(),
                                    style = MaterialTheme.typography.displayLarge,
                                    modifier = Modifier
                                        .padding(horizontal = 36.dp, vertical = 18.dp)
                                        .testTag("game_countdown_number"),
                                )
                            }
                        }
                    }
                }
            } else {
                Column(
                    modifier = Modifier
                        .widthIn(max = 600.dp)
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    // Header row with big letter tile + finished count
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Surface(
                            color = GoldTile,
                            contentColor = OnGoldTile,
                            shape = RoundedCornerShape(20.dp),
                            shadowElevation = 2.dp,
                        ) {
                            Column(
                                modifier = Modifier.padding(horizontal = 24.dp, vertical = 10.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                Text(
                                    text = stringResource(R.string.game_letter_label),
                                    style = MaterialTheme.typography.labelMedium,
                                )
                                Text(
                                    text = round.letter,
                                    style = MaterialTheme.typography.displayLarge,
                                    modifier = Modifier.testTag("game_round_letter"),
                                )
                            }
                        }

                        Surface(
                            color = MaterialTheme.colorScheme.secondaryContainer,
                            contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
                            shape = MaterialTheme.shapes.medium,
                        ) {
                            Text(
                                text = stringResource(R.string.game_finished_count, round.finishedCount.toInt()),
                                style = MaterialTheme.typography.labelLarge,
                                modifier = Modifier
                                    .padding(horizontal = 14.dp, vertical = 10.dp)
                                    .testTag("game_finished_count_badge"),
                            )
                        }
                    }

                    AnimatedVisibility(visible = round.parsedStatus == RoundStatus.LOCKED) {
                        Surface(
                            color = MaterialTheme.colorScheme.primaryContainer,
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            shape = MaterialTheme.shapes.medium,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Icon(Icons.Filled.Lock, contentDescription = null)
                                Text(
                                    text = stringResource(R.string.game_locked_banner),
                                    style = MaterialTheme.typography.titleMedium,
                                    modifier = Modifier.weight(1f),
                                )
                                OutlinedButton(
                                    onClick = onProceedToVoting,
                                    modifier = Modifier.testTag("game_proceed_voting_button"),
                                ) {
                                    Text(stringResource(R.string.game_proceed_voting))
                                }
                            }
                        }
                    }

                    AnswerCategoryField(
                        value = drafts.country,
                        onValueChange = { txt ->
                            if (txt.length <= 60) onDraftChange { it.copy(country = txt) }
                        },
                        label = stringResource(R.string.game_field_country),
                        icon = Icons.Filled.Public,
                        status = validation.country,
                        targetLetter = round.letter,
                        isCountryField = true,
                        enabled = inputsEnabled,
                        imeAction = ImeAction.Next,
                        testTag = "answer_country_input",
                    )

                    AnswerCategoryField(
                        value = drafts.animal,
                        onValueChange = { txt ->
                            if (txt.length <= 60) onDraftChange { it.copy(animal = txt) }
                        },
                        label = stringResource(R.string.game_field_animal),
                        icon = Icons.Filled.Pets,
                        status = validation.animal,
                        targetLetter = round.letter,
                        isCountryField = false,
                        enabled = inputsEnabled,
                        imeAction = ImeAction.Next,
                        testTag = "answer_animal_input",
                    )

                    AnswerCategoryField(
                        value = drafts.personName,
                        onValueChange = { txt ->
                            if (txt.length <= 60) onDraftChange { it.copy(personName = txt) }
                        },
                        label = stringResource(R.string.game_field_name),
                        icon = Icons.Filled.Person,
                        status = validation.personName,
                        targetLetter = round.letter,
                        isCountryField = false,
                        enabled = inputsEnabled,
                        imeAction = ImeAction.Next,
                        testTag = "answer_name_input",
                    )

                    AnswerCategoryField(
                        value = drafts.objectItem,
                        onValueChange = { txt ->
                            if (txt.length <= 60) onDraftChange { it.copy(objectItem = txt) }
                        },
                        label = stringResource(R.string.game_field_object),
                        icon = Icons.Filled.Widgets,
                        status = validation.objectItem,
                        targetLetter = round.letter,
                        isCountryField = false,
                        enabled = inputsEnabled,
                        imeAction = ImeAction.Done,
                        onDone = {
                            if (inputsEnabled && validation.allValid) onFinishRound()
                        },
                        testTag = "answer_object_input",
                    )

                    if (errorMessage != null) {
                        Surface(
                            color = MaterialTheme.colorScheme.errorContainer,
                            contentColor = MaterialTheme.colorScheme.onErrorContainer,
                            shape = MaterialTheme.shapes.small,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                text = errorMessage,
                                style = MaterialTheme.typography.bodyMedium,
                                modifier = Modifier.padding(12.dp),
                            )
                        }
                    }

                    Button(
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                            onFinishRound()
                        },
                        enabled = inputsEnabled && validation.allValid,
                        colors = ButtonDefaults.buttonColors(
                            containerColor = MaterialTheme.colorScheme.tertiary,
                            contentColor = MaterialTheme.colorScheme.onTertiary,
                        ),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(56.dp)
                            .testTag("game_finish_button"),
                    ) {
                        if (isBusy) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(22.dp),
                                color = MaterialTheme.colorScheme.onTertiary,
                                strokeWidth = 2.dp,
                            )
                            Spacer(Modifier.width(10.dp))
                            Text(stringResource(R.string.game_finishing))
                        } else {
                            Icon(Icons.Filled.Bolt, contentDescription = null)
                            Spacer(Modifier.width(8.dp))
                            Text(
                                text = stringResource(R.string.game_finish_button),
                                style = MaterialTheme.typography.titleLarge,
                                fontWeight = FontWeight.Bold,
                            )
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                }
            }
        }
    }

    if (showLeaveConfirm) {
        AlertDialog(
            onDismissRequest = { showLeaveConfirm = false },
            title = { Text(stringResource(R.string.lobby_leave_room)) },
            text = { Text(stringResource(R.string.final_ended_insufficient)) },
            confirmButton = {
                Button(
                    onClick = {
                        showLeaveConfirm = false
                        onLeaveRoom()
                    },
                ) { Text(stringResource(R.string.common_confirm)) }
            },
            dismissButton = {
                TextButton(onClick = { showLeaveConfirm = false }) {
                    Text(stringResource(R.string.common_cancel))
                }
            },
        )
    }
}

@Composable
private fun AnswerCategoryField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    icon: ImageVector,
    status: FieldCheckStatus,
    targetLetter: String,
    isCountryField: Boolean,
    enabled: Boolean,
    imeAction: ImeAction,
    onDone: () -> Unit = {},
    testTag: String,
) {
    val isValid = status == FieldCheckStatus.VALID
    val showIssue = value.isNotBlank() && !isValid

    val supportText = when (status) {
        FieldCheckStatus.VALID -> if (isCountryField) {
            stringResource(R.string.game_hint_country_match)
        } else {
            stringResource(R.string.game_hint_valid)
        }
        FieldCheckStatus.PROFANITY -> stringResource(R.string.game_hint_profanity)
        FieldCheckStatus.COUNTRY_UNKNOWN -> stringResource(R.string.game_hint_country_unmatched)
        FieldCheckStatus.EMPTY,
        FieldCheckStatus.TOO_SHORT,
        FieldCheckStatus.WRONG_LETTER -> stringResource(R.string.game_hint_starts_with, targetLetter)
    }

    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        enabled = enabled,
        singleLine = true,
        label = { Text(label) },
        leadingIcon = { Icon(icon, contentDescription = null) },
        trailingIcon = {
            when {
                isValid -> Icon(
                    imageVector = Icons.Filled.CheckCircle,
                    contentDescription = stringResource(R.string.results_status_valid),
                    tint = MaterialTheme.colorScheme.tertiary,
                )
                showIssue -> Icon(
                    imageVector = Icons.Filled.ErrorOutline,
                    contentDescription = stringResource(R.string.results_status_invalid),
                    tint = MaterialTheme.colorScheme.error,
                )
            }
        },
        supportingText = {
            Text(
                text = supportText,
                color = when {
                    isValid -> MaterialTheme.colorScheme.tertiary
                    showIssue -> MaterialTheme.colorScheme.error
                    else -> MaterialTheme.colorScheme.onSurfaceVariant
                },
                textAlign = TextAlign.Start,
            )
        },
        isError = showIssue,
        keyboardOptions = KeyboardOptions(imeAction = imeAction),
        keyboardActions = KeyboardActions(onDone = { onDone() }),
        modifier = Modifier
            .fillMaxWidth()
            .testTag(testTag),
    )
}
