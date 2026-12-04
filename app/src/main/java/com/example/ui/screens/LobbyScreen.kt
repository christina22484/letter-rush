package com.example.ui.screens

import android.content.Intent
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Flag
import androidx.compose.material.icons.filled.PersonRemove
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.R
import com.example.domain.GameLanguage
import com.example.domain.Room
import com.example.domain.RoomPlayer
import com.example.ui.components.QrCodeCard
import com.example.ui.components.ReportPlayerDialog
import com.example.ui.theme.GoldTile
import com.example.ui.theme.OnGoldTile
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LobbyScreen(
    room: Room,
    players: List<RoomPlayer>,
    currentUserId: String,
    isBusy: Boolean,
    errorMessage: String?,
    onStartGame: () -> Unit,
    onStartSoloPreview: () -> Unit,
    onLeaveRoom: () -> Unit,
    onKickPlayer: (String) -> Unit,
    onReportPlayer: (reportedUid: String, reason: String, excerpt: String) -> Unit,
) {
    BackHandler(onBack = onLeaveRoom)

    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    var reportTarget by remember { mutableStateOf<RoomPlayer?>(null) }

    val isHost = room.hostUid == currentUserId
    val canStart = isHost && players.size >= 2 && !isBusy
    val copiedMsg = stringResource(R.string.lobby_code_copied)
    val shareMsg = stringResource(R.string.lobby_share_message, room.code)
    val reportSentMsg = stringResource(R.string.report_sent)

    Scaffold(
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.lobby_title)) },
                actions = {
                    IconButton(
                        onClick = onLeaveRoom,
                        modifier = Modifier.testTag("lobby_leave_button"),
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
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                if (isHost && players.size == 1) {
                    FilledTonalButton(
                        onClick = onStartSoloPreview,
                        enabled = !isBusy,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(50.dp)
                            .testTag("lobby_preview_solo_top_button"),
                    ) {
                        Icon(Icons.Filled.PlayArrow, contentDescription = null)
                        Spacer(Modifier.width(8.dp))
                        Text(stringResource(R.string.lobby_preview_solo))
                    }
                }

                // Code + QR Invite Card
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                    elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(20.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(
                            text = stringResource(R.string.lobby_code_label),
                            style = MaterialTheme.typography.labelLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Surface(
                            color = GoldTile,
                            contentColor = OnGoldTile,
                            shape = MaterialTheme.shapes.medium,
                        ) {
                            Text(
                                text = room.code,
                                style = MaterialTheme.typography.displayMedium.copy(
                                    letterSpacing = 4.sp,
                                ),
                                modifier = Modifier
                                    .padding(horizontal = 24.dp, vertical = 10.dp)
                                    .testTag("lobby_room_code_text"),
                            )
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            OutlinedButton(
                                onClick = {
                                    clipboard.setText(AnnotatedString(room.code))
                                    scope.launch { snackbarHostState.showSnackbar(copiedMsg) }
                                },
                                modifier = Modifier
                                    .height(48.dp)
                                    .testTag("lobby_copy_code_button"),
                            ) {
                                Icon(Icons.Filled.ContentCopy, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.lobby_copy_code))
                            }
                            OutlinedButton(
                                onClick = {
                                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                        putExtra(Intent.EXTRA_TEXT, shareMsg)
                                        type = "text/plain"
                                    }
                                    context.startActivity(Intent.createChooser(sendIntent, null))
                                },
                                modifier = Modifier
                                    .height(48.dp)
                                    .testTag("lobby_share_button"),
                            ) {
                                Icon(Icons.Filled.Share, contentDescription = null)
                                Spacer(Modifier.width(6.dp))
                                Text(stringResource(R.string.lobby_share_invite))
                            }
                        }

                        QrCodeCard(code = room.code)

                        val langLabel = if (room.parsedLanguage == GameLanguage.AR) {
                            stringResource(R.string.create_room_lang_arabic)
                        } else {
                            stringResource(R.string.create_room_lang_english)
                        }
                        val hardLabel = if (room.includeHardLetters) {
                            stringResource(R.string.lobby_hard_included)
                        } else {
                            stringResource(R.string.lobby_hard_excluded)
                        }
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            AssistChip(
                                onClick = {},
                                label = {
                                    Text(
                                        stringResource(
                                            R.string.lobby_config_summary,
                                            langLabel,
                                            room.totalRounds.toInt(),
                                        )
                                    )
                                },
                            )
                            AssistChip(
                                onClick = {},
                                label = { Text(hardLabel) },
                            )
                        }
                    }
                }

                // Player Roster Card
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
                            text = stringResource(R.string.lobby_players_header, players.size),
                            style = MaterialTheme.typography.titleLarge,
                        )
                        players.forEach { player ->
                            Surface(
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                                shape = MaterialTheme.shapes.medium,
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 14.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                                ) {
                                    Text(
                                        text = player.nickname,
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.weight(1f),
                                    )
                                    if (player.hostFlag) {
                                        Surface(
                                            color = MaterialTheme.colorScheme.primaryContainer,
                                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                                            shape = MaterialTheme.shapes.small,
                                        ) {
                                            Row(
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Filled.Star,
                                                    contentDescription = null,
                                                    modifier = Modifier.size(14.dp),
                                                )
                                                Spacer(Modifier.width(4.dp))
                                                Text(
                                                    text = stringResource(R.string.lobby_host_badge),
                                                    style = MaterialTheme.typography.labelMedium,
                                                )
                                            }
                                        }
                                    }
                                    if (player.uid == currentUserId) {
                                        Surface(
                                            color = MaterialTheme.colorScheme.tertiaryContainer,
                                            contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
                                            shape = MaterialTheme.shapes.small,
                                        ) {
                                            Text(
                                                text = stringResource(R.string.lobby_you_badge),
                                                style = MaterialTheme.typography.labelMedium,
                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                            )
                                        }
                                    } else {
                                        IconButton(
                                            onClick = { reportTarget = player },
                                            modifier = Modifier.testTag("report_player_${player.uid}"),
                                        ) {
                                            Icon(
                                                imageVector = Icons.Filled.Flag,
                                                contentDescription = stringResource(R.string.lobby_report_player),
                                            )
                                        }
                                        if (isHost) {
                                            IconButton(
                                                onClick = { onKickPlayer(player.uid) },
                                                modifier = Modifier.testTag("kick_player_${player.uid}"),
                                            ) {
                                                Icon(
                                                    imageVector = Icons.Filled.PersonRemove,
                                                    contentDescription = stringResource(R.string.lobby_kick_player),
                                                    tint = MaterialTheme.colorScheme.error,
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text(
                            text = when {
                                players.size < 2 -> stringResource(R.string.lobby_need_more_players)
                                isHost -> stringResource(R.string.lobby_ready_to_start, players.size)
                                else -> stringResource(R.string.lobby_waiting_for_host)
                            },
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }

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

                if (isHost) {
                    Button(
                        onClick = onStartGame,
                        enabled = canStart,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(54.dp)
                            .testTag("lobby_start_game_button"),
                    ) {
                        if (isBusy) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(22.dp),
                                color = MaterialTheme.colorScheme.onPrimary,
                                strokeWidth = 2.dp,
                            )
                            Spacer(Modifier.width(10.dp))
                            Text(stringResource(R.string.lobby_starting))
                        } else {
                            Icon(Icons.Filled.PlayArrow, contentDescription = null)
                            Spacer(Modifier.width(8.dp))
                            Text(stringResource(R.string.lobby_start_game))
                        }
                    }
                }
            }
        }
    }

    reportTarget?.let { target ->
        ReportPlayerDialog(
            targetNickname = target.nickname,
            onDismiss = { reportTarget = null },
            onSubmit = { reason ->
                onReportPlayer(target.uid, reason, target.nickname)
                reportTarget = null
                scope.launch { snackbarHostState.showSnackbar(reportSentMsg) }
            },
        )
    }
}
