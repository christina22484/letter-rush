package com.example.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Replay
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.example.R
import com.example.domain.AnswerFieldKey
import com.example.domain.Room
import com.example.domain.RoomPlayer
import com.example.domain.RoundDoc
import com.example.domain.RoundValidation
import com.example.domain.SubmissionDoc
import com.example.domain.VoteDoc
import com.example.ui.components.ReportPlayerDialog
import com.example.ui.components.SoundEffectsPlayer
import com.example.ui.theme.GoldTile
import com.example.ui.theme.OnGoldTile
import kotlinx.coroutines.launch
import kotlin.math.ceil

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VotingScreen(
    room: Room,
    round: RoundDoc,
    players: List<RoomPlayer>,
    submissions: List<SubmissionDoc>,
    localRejections: Set<String>,
    currentUserId: String,
    nowMillis: Long,
    isBusy: Boolean,
    onToggleRejection: (targetUid: String, field: AnswerFieldKey) -> Unit,
    onTallyNow: () -> Unit,
    onReportPlayer: (reportedUid: String, reason: String, excerpt: String) -> Unit,
) {
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    var reportTarget by remember { mutableStateOf<Pair<RoomPlayer, String>?>(null) }
    val reportSentMsg = stringResource(R.string.report_sent)

    val voteStartedMs = round.votingStartedAt?.toDate()?.time ?: nowMillis
    val totalVoteMs = round.votingSeconds * 1000L
    val remainingMs = (totalVoteMs - (nowMillis - voteStartedMs)).coerceIn(0L, totalVoteMs)
    val secondsLeft = ceil(remainingMs / 1000.0).toInt().coerceIn(0, round.votingSeconds.toInt())
    val progress = (remainingMs.toFloat() / totalVoteMs.toFloat().coerceAtLeast(1f)).coerceIn(0f, 1f)

    val playerNames = remember(players) { players.associate { it.uid to it.nickname } }
    val peerSubmissions = remember(submissions, currentUserId) {
        submissions.filter { it.uid != currentUserId }
    }
    val mySub = remember(submissions, currentUserId) {
        submissions.firstOrNull { it.uid == currentUserId }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text("${stringResource(R.string.voting_title)} • ${round.letter}") },
                actions = {
                    Surface(
                        color = MaterialTheme.colorScheme.secondaryContainer,
                        contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
                        shape = RoundedCornerShape(50),
                        modifier = Modifier.padding(end = 12.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(Icons.Filled.Timer, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = stringResource(R.string.voting_timer_seconds, secondsLeft),
                                style = MaterialTheme.typography.labelLarge,
                                modifier = Modifier.testTag("voting_timer_text"),
                            )
                        }
                    }
                },
            )
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                LinearProgressIndicator(
                    progress = { progress },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(8.dp),
                )

                Text(
                    text = stringResource(R.string.voting_subtitle),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )

                if (peerSubmissions.isEmpty()) {
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text = stringResource(R.string.voting_no_other_submissions),
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.padding(20.dp),
                        )
                    }
                } else {
                    peerSubmissions.forEach { sub ->
                        val nickname = playerNames[sub.uid] ?: sub.uid.take(8)
                        Card(
                            modifier = Modifier.fillMaxWidth(),
                            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                            elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                        ) {
                            Column(
                                modifier = Modifier.padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = nickname,
                                        style = MaterialTheme.typography.titleLarge,
                                        modifier = Modifier.weight(1f),
                                    )
                                    if (sub.finishOrder > 0L) {
                                        Surface(
                                            color = GoldTile,
                                            contentColor = OnGoldTile,
                                            shape = MaterialTheme.shapes.small,
                                        ) {
                                            Text(
                                                text = stringResource(R.string.results_finish_order, sub.finishOrder.toInt()),
                                                style = MaterialTheme.typography.labelLarge,
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            )
                                        }
                                    }
                                    val targetPlayer = players.firstOrNull { it.uid == sub.uid }
                                    if (targetPlayer != null) {
                                        IconButton(
                                            onClick = {
                                                val excerpt = listOf(sub.country, sub.animal, sub.personName, sub.objectItem)
                                                    .filter { it.isNotBlank() }
                                                    .joinToString(", ")
                                                reportTarget = targetPlayer to excerpt
                                            },
                                        ) {
                                            Icon(
                                                imageVector = Icons.Filled.Flag,
                                                contentDescription = stringResource(R.string.lobby_report_player),
                                            )
                                        }
                                    }
                                }

                                // Country (auto checked)
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = stringResource(R.string.game_field_country),
                                            style = MaterialTheme.typography.labelMedium,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                        Text(
                                            text = sub.country.ifBlank { "—" },
                                            style = MaterialTheme.typography.bodyLarge,
                                            fontWeight = FontWeight.SemiBold,
                                        )
                                    }
                                    Surface(
                                        color = if (sub.countryValid) MaterialTheme.colorScheme.tertiaryContainer
                                        else MaterialTheme.colorScheme.errorContainer,
                                        contentColor = if (sub.countryValid) MaterialTheme.colorScheme.onTertiaryContainer
                                        else MaterialTheme.colorScheme.onErrorContainer,
                                        shape = MaterialTheme.shapes.small,
                                    ) {
                                        Text(
                                            text = if (sub.countryValid) stringResource(R.string.voting_auto_verified)
                                            else stringResource(R.string.voting_auto_invalid),
                                            style = MaterialTheme.typography.labelMedium,
                                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                        )
                                    }
                                }

                                VoteAnswerRow(
                                    label = stringResource(R.string.game_field_animal),
                                    answer = sub.animal,
                                    rejected = RoundValidation.voteKey(sub.uid, AnswerFieldKey.ANIMAL) in localRejections,
                                    onToggle = { onToggleRejection(sub.uid, AnswerFieldKey.ANIMAL) },
                                    testTag = "vote_reject_${sub.uid}_animal",
                                )
                                VoteAnswerRow(
                                    label = stringResource(R.string.game_field_name),
                                    answer = sub.personName,
                                    rejected = RoundValidation.voteKey(sub.uid, AnswerFieldKey.PERSON_NAME) in localRejections,
                                    onToggle = { onToggleRejection(sub.uid, AnswerFieldKey.PERSON_NAME) },
                                    testTag = "vote_reject_${sub.uid}_name",
                                )
                                VoteAnswerRow(
                                    label = stringResource(R.string.game_field_object),
                                    answer = sub.objectItem,
                                    rejected = RoundValidation.voteKey(sub.uid, AnswerFieldKey.OBJECT_ITEM) in localRejections,
                                    onToggle = { onToggleRejection(sub.uid, AnswerFieldKey.OBJECT_ITEM) },
                                    testTag = "vote_reject_${sub.uid}_object",
                                )
                            }
                        }
                    }
                }

                if (mySub != null) {
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.6f),
                        shape = MaterialTheme.shapes.medium,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(
                            modifier = Modifier.padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Text(
                                text = stringResource(R.string.voting_your_answers),
                                style = MaterialTheme.typography.labelLarge,
                            )
                            Text(
                                text = "${mySub.country.ifBlank { "—" }} • ${mySub.animal.ifBlank { "—" }} • ${mySub.personName.ifBlank { "—" }} • ${mySub.objectItem.ifBlank { "—" }}",
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        }
                    }
                }

                Button(
                    onClick = onTallyNow,
                    enabled = !isBusy,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .testTag("voting_tally_now_button"),
                ) {
                    Text(stringResource(R.string.voting_finish_early))
                }
            }
        }
    }

    reportTarget?.let { (player, excerpt) ->
        ReportPlayerDialog(
            targetNickname = player.nickname,
            onDismiss = { reportTarget = null },
            onSubmit = { reason ->
                onReportPlayer(player.uid, reason, excerpt)
                reportTarget = null
                scope.launch { snackbarHostState.showSnackbar(reportSentMsg) }
            },
        )
    }
}

@Composable
private fun VoteAnswerRow(
    label: String,
    answer: String,
    rejected: Boolean,
    onToggle: () -> Unit,
    testTag: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = answer.ifBlank { "—" },
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.SemiBold,
            )
        }
        FilterChip(
            selected = rejected,
            onClick = onToggle,
            enabled = answer.isNotBlank(),
            label = {
                Text(
                    if (rejected) stringResource(R.string.voting_rejected)
                    else stringResource(R.string.voting_reject)
                )
            },
            leadingIcon = {
                Icon(
                    imageVector = if (rejected) Icons.Filled.Cancel else Icons.Filled.CheckCircle,
                    contentDescription = null,
                    modifier = Modifier.size(18.dp),
                )
            },
            colors = FilterChipDefaults.filterChipColors(
                selectedContainerColor = MaterialTheme.colorScheme.errorContainer,
                selectedLabelColor = MaterialTheme.colorScheme.onErrorContainer,
                selectedLeadingIconColor = MaterialTheme.colorScheme.error,
            ),
            modifier = Modifier.testTag(testTag),
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RoundResultsScreen(
    room: Room,
    round: RoundDoc,
    players: List<RoomPlayer>,
    submissions: List<SubmissionDoc>,
    votes: List<VoteDoc>,
    currentUserId: String,
    soundEnabled: Boolean,
    isBusy: Boolean,
    onNextRound: () -> Unit,
    onFinishGame: () -> Unit,
) {
    val outcome = remember(submissions, votes, players.size, round.letter, room.gameLanguage) {
        RoundValidation.resolveRound(
            submissions = submissions,
            votes = votes,
            activePlayerCount = maxOf(players.size, room.playerCount.toInt()),
            targetLetter = round.letter,
            language = room.parsedLanguage,
        )
    }

    val playerNames = remember(players) { players.associate { it.uid to it.nickname } }
    val isHost = room.hostUid == currentUserId
    val isLastRound = round.roundNumber >= room.totalRounds
    val winnerUid = round.winnerUid ?: outcome.winnerUid

    LaunchedEffect(round.id, winnerUid) {
        if (!winnerUid.isNullOrBlank()) {
            SoundEffectsPlayer.playWinChime(soundEnabled)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(stringResource(R.string.results_title, round.roundNumber.toInt()))
                },
            )
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 640.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Surface(
                    color = if (!winnerUid.isNullOrBlank()) GoldTile else MaterialTheme.colorScheme.surfaceVariant,
                    contentColor = if (!winnerUid.isNullOrBlank()) OnGoldTile else MaterialTheme.colorScheme.onSurfaceVariant,
                    shape = MaterialTheme.shapes.large,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.padding(20.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Filled.EmojiEvents,
                            contentDescription = null,
                            modifier = Modifier.size(36.dp),
                        )
                        val bannerText = when {
                            winnerUid.isNullOrBlank() -> stringResource(R.string.results_no_winner_banner)
                            round.resolutionReason == "fallback_finisher" -> stringResource(
                                R.string.results_fallback_winner_banner,
                                playerNames[winnerUid] ?: winnerUid.take(8),
                            )
                            else -> stringResource(
                                R.string.results_winner_banner,
                                playerNames[winnerUid] ?: winnerUid.take(8),
                            )
                        }
                        Text(
                            text = bannerText,
                            style = MaterialTheme.typography.headlineMedium,
                            modifier = Modifier.testTag("results_winner_banner"),
                        )
                    }
                }

                outcome.evaluatedSubmissions.forEach { eval ->
                    val nickname = playerNames[eval.submission.uid] ?: eval.submission.uid.take(8)
                    val isRoundWinner = eval.submission.uid == winnerUid
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        colors = CardDefaults.cardColors(
                            containerColor = if (isRoundWinner) {
                                MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f)
                            } else {
                                MaterialTheme.colorScheme.surface
                            },
                        ),
                        elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = nickname,
                                    style = MaterialTheme.typography.titleLarge,
                                )
                                if (eval.submission.finishOrder > 0L) {
                                    Text(
                                        text = stringResource(
                                            R.string.results_finish_order,
                                            eval.submission.finishOrder.toInt(),
                                        ),
                                        style = MaterialTheme.typography.labelLarge,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            }
                            ResultAnswerLine(
                                category = stringResource(R.string.game_field_country),
                                value = eval.submission.country,
                                isValid = eval.countryValid,
                                isRejectedByPeers = false,
                            )
                            ResultAnswerLine(
                                category = stringResource(R.string.game_field_animal),
                                value = eval.submission.animal,
                                isValid = eval.animalValid,
                                isRejectedByPeers = eval.animalRejectedByPeers,
                            )
                            ResultAnswerLine(
                                category = stringResource(R.string.game_field_name),
                                value = eval.submission.personName,
                                isValid = eval.personNameValid,
                                isRejectedByPeers = eval.personNameRejectedByPeers,
                            )
                            ResultAnswerLine(
                                category = stringResource(R.string.game_field_object),
                                value = eval.submission.objectItem,
                                isValid = eval.objectItemValid,
                                isRejectedByPeers = eval.objectItemRejectedByPeers,
                            )
                        }
                    }
                }

                if (isHost) {
                    Button(
                        onClick = { if (isLastRound) onFinishGame() else onNextRound() },
                        enabled = !isBusy,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(54.dp)
                            .testTag("results_continue_button"),
                    ) {
                        Text(
                            text = if (isLastRound) {
                                stringResource(R.string.results_final_standings)
                            } else {
                                stringResource(R.string.results_next_round)
                            },
                            style = MaterialTheme.typography.titleMedium,
                        )
                        Spacer(Modifier.width(8.dp))
                        Icon(Icons.AutoMirrored.Filled.ArrowForward, contentDescription = null)
                    }
                } else {
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        shape = MaterialTheme.shapes.medium,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = stringResource(R.string.results_waiting_host),
                            style = MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.padding(16.dp),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ResultAnswerLine(
    category: String,
    value: String,
    isValid: Boolean,
    isRejectedByPeers: Boolean,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "$category: ${value.ifBlank { "—" }}",
            style = MaterialTheme.typography.bodyLarge,
            modifier = Modifier.weight(1f),
        )
        Surface(
            color = if (isValid) MaterialTheme.colorScheme.tertiaryContainer
            else MaterialTheme.colorScheme.errorContainer,
            contentColor = if (isValid) MaterialTheme.colorScheme.onTertiaryContainer
            else MaterialTheme.colorScheme.onErrorContainer,
            shape = MaterialTheme.shapes.small,
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Icon(
                    imageVector = if (isValid) Icons.Filled.CheckCircle else Icons.Filled.Cancel,
                    contentDescription = null,
                    modifier = Modifier.size(14.dp),
                )
                Text(
                    text = when {
                        isValid -> stringResource(R.string.results_status_valid)
                        isRejectedByPeers -> stringResource(R.string.results_status_rejected)
                        else -> stringResource(R.string.results_status_invalid)
                    },
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FinalResultsScreen(
    room: Room,
    players: List<RoomPlayer>,
    isBusy: Boolean,
    onPlayAgain: () -> Unit,
    onLeaveToHome: () -> Unit,
) {
    BackHandler(onBack = onLeaveToHome)

    val sortedPlayers = remember(players) {
        players.sortedWith(
            compareByDescending<RoomPlayer> { it.score }
                .thenBy { it.nickname }
        )
    }
    val topScore = sortedPlayers.firstOrNull()?.score ?: 0L
    val champions = sortedPlayers.filter { it.score == topScore && topScore > 0L }

    Scaffold(
        topBar = {
            TopAppBar(title = { Text(stringResource(R.string.final_title)) })
        },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .widthIn(max = 600.dp)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                if (room.endReason == "insufficient_players") {
                    Surface(
                        color = MaterialTheme.colorScheme.secondaryContainer,
                        contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
                        shape = MaterialTheme.shapes.medium,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = stringResource(R.string.final_ended_insufficient),
                            style = MaterialTheme.typography.bodyMedium,
                            modifier = Modifier.padding(14.dp),
                        )
                    }
                }

                Surface(
                    color = GoldTile,
                    contentColor = OnGoldTile,
                    shape = MaterialTheme.shapes.large,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(
                        modifier = Modifier.padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Filled.EmojiEvents,
                            contentDescription = null,
                            modifier = Modifier.size(48.dp),
                        )
                        val titleText = when {
                            champions.size == 1 -> stringResource(R.string.final_winner_title, champions.first().nickname)
                            champions.size > 1 -> stringResource(R.string.final_tie_title)
                            else -> stringResource(R.string.final_title)
                        }
                        Text(
                            text = titleText,
                            style = MaterialTheme.typography.headlineLarge,
                            modifier = Modifier.testTag("final_champion_banner"),
                        )
                    }
                }

                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                ) {
                    Column(
                        modifier = Modifier.padding(20.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(
                            text = stringResource(R.string.final_leaderboard),
                            style = MaterialTheme.typography.titleLarge,
                        )
                        sortedPlayers.forEachIndexed { index, player ->
                            Surface(
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                                shape = MaterialTheme.shapes.medium,
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 16.dp, vertical = 12.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = "${index + 1}. ${player.nickname}",
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                    )
                                    Text(
                                        text = stringResource(R.string.final_score_wins, player.score.toInt()),
                                        style = MaterialTheme.typography.titleMedium,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                            }
                        }
                    }
                }

                Button(
                    onClick = onPlayAgain,
                    enabled = !isBusy,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(54.dp)
                        .testTag("final_play_again_button"),
                ) {
                    Icon(Icons.Filled.Replay, contentDescription = null)
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(R.string.final_play_again))
                }

                OutlinedButton(
                    onClick = onLeaveToHome,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .testTag("final_leave_button"),
                ) {
                    Icon(Icons.Filled.Home, contentDescription = null)
                    Spacer(Modifier.width(8.dp))
                    Text(stringResource(R.string.final_leave))
                }
            }
        }
    }
}
