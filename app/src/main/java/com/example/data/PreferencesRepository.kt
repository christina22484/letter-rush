package com.example.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.example.ui.theme.ThemePreference
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "letter_rush_prefs")

data class UserPrefsState(
    val uiLocale: String = "system", // "system", "en", "ar"
    val themePreference: ThemePreference = ThemePreference.SYSTEM,
    val soundEnabled: Boolean = true,
    val ageConfirmed: Boolean = false,
    val cachedNickname: String = "",
)

class PreferencesRepository(private val context: Context) {

    private object Keys {
        val UI_LOCALE = stringPreferencesKey("ui_locale")
        val THEME = stringPreferencesKey("theme_pref")
        val SOUND_ENABLED = booleanPreferencesKey("sound_enabled")
        val AGE_CONFIRMED = booleanPreferencesKey("age_confirmed")
        val CACHED_NICKNAME = stringPreferencesKey("cached_nickname")
    }

    val preferencesFlow: Flow<UserPrefsState> = context.dataStore.data.map { prefs ->
        val themeStr = prefs[Keys.THEME] ?: ThemePreference.SYSTEM.name
        val theme = ThemePreference.entries.firstOrNull { it.name == themeStr } ?: ThemePreference.SYSTEM
        UserPrefsState(
            uiLocale = prefs[Keys.UI_LOCALE] ?: "system",
            themePreference = theme,
            soundEnabled = prefs[Keys.SOUND_ENABLED] ?: true,
            ageConfirmed = prefs[Keys.AGE_CONFIRMED] ?: false,
            cachedNickname = prefs[Keys.CACHED_NICKNAME] ?: "",
        )
    }

    suspend fun setUiLocale(locale: String) {
        context.dataStore.edit { it[Keys.UI_LOCALE] = locale }
    }

    suspend fun setThemePreference(theme: ThemePreference) {
        context.dataStore.edit { it[Keys.THEME] = theme.name }
    }

    suspend fun setSoundEnabled(enabled: Boolean) {
        context.dataStore.edit { it[Keys.SOUND_ENABLED] = enabled }
    }

    suspend fun setOnboardingCache(nickname: String, ageConfirmed: Boolean) {
        context.dataStore.edit {
            it[Keys.CACHED_NICKNAME] = nickname
            it[Keys.AGE_CONFIRMED] = ageConfirmed
        }
    }

    suspend fun clearAll() {
        context.dataStore.edit { it.clear() }
    }
}
