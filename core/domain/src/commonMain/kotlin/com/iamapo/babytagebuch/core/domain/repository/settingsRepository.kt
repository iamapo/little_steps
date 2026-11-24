package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.ReminderSettings
import kotlinx.coroutines.flow.Flow

/** Device-local settings, never synced. */
interface SettingsRepository {
    fun observeReminderSettings(): Flow<ReminderSettings>

    suspend fun saveReminderSettings(settings: ReminderSettings)

    fun observeAppLockEnabled(): Flow<Boolean>

    suspend fun setAppLockEnabled(isEnabled: Boolean)

    /** Child shown in the UI when more than one exists (e.g. own + shared diary). */
    fun observeSelectedChildId(): Flow<String?>

    suspend fun setSelectedChildId(childId: String)
}
