package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToOneOrNull
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.model.ReminderSettings
import com.iamapo.babytagebuch.core.domain.repository.SettingsRepository
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext

internal class SqlSettingsRepository(
    private val database: DiaryDatabase,
    private val dispatcher: CoroutineDispatcher,
) : SettingsRepository {
    private fun observe(key: String): Flow<String?> =
        database.settingEntityQueries.selectByKey(key).asFlow().mapToOneOrNull(dispatcher)

    private suspend fun put(
        key: String,
        value: String,
    ) = withContext(dispatcher) {
        database.settingEntityQueries.upsert(key, value)
        Unit
    }

    // Stored as "enabled;hour;minute;weekly" – four values do not justify a serialization library.
    override fun observeReminderSettings(): Flow<ReminderSettings> = observe(KEY_REMINDER).map { value ->
        val parts = value?.split(";")
        if (parts == null || parts.size != 4) {
            ReminderSettings.DEFAULT
        } else {
            ReminderSettings(
                isEnabled = parts[0] == "1",
                hour = parts[1].toIntOrNull() ?: ReminderSettings.DEFAULT.hour,
                minute = parts[2].toIntOrNull() ?: ReminderSettings.DEFAULT.minute,
                isWeeklyUntilThreeMonths = parts[3] == "1",
            )
        }
    }

    override suspend fun saveReminderSettings(settings: ReminderSettings) {
        val enabled = if (settings.isEnabled) "1" else "0"
        val weekly = if (settings.isWeeklyUntilThreeMonths) "1" else "0"
        put(KEY_REMINDER, "$enabled;${settings.hour};${settings.minute};$weekly")
    }

    override fun observeAppLockEnabled(): Flow<Boolean> = observe(KEY_APP_LOCK).map { it == "1" }

    override suspend fun setAppLockEnabled(isEnabled: Boolean) {
        put(KEY_APP_LOCK, if (isEnabled) "1" else "0")
    }

    override fun observeSelectedChildId(): Flow<String?> = observe(KEY_SELECTED_CHILD)

    override suspend fun setSelectedChildId(childId: String) {
        put(KEY_SELECTED_CHILD, childId)
    }

    private companion object {
        const val KEY_SELECTED_CHILD = "selectedChild"
        const val KEY_REMINDER = "reminder"
        const val KEY_APP_LOCK = "appLock"
    }
}
