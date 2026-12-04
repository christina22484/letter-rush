package com.example

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.example.data.PreferencesRepository
import com.example.ui.AppRoot

class MainActivity : ComponentActivity() {
    private var pendingJoinCode by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        pendingJoinCode = extractJoinCode(intent)
        val preferencesRepository = PreferencesRepository(applicationContext)
        setContent {
            AppRoot(
                preferencesRepository = preferencesRepository,
                pendingJoinCode = pendingJoinCode,
                onJoinCodeConsumed = { pendingJoinCode = null },
            )
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        extractJoinCode(intent)?.let { pendingJoinCode = it }
    }

    private fun extractJoinCode(intent: Intent?): String? {
        val uri = intent?.data ?: return null
        if (uri.scheme != "letterrush" || uri.host != "join") return null
        val candidate = uri.pathSegments.firstOrNull()?.trim()?.uppercase() ?: return null
        return candidate.takeIf { it.matches(Regex("^[A-Z0-9]{6}$")) }
    }
}
