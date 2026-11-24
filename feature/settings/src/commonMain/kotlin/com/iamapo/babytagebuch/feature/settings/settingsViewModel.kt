package com.iamapo.babytagebuch.feature.settings

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.ReminderSettings
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.SettingsRepository
import com.iamapo.babytagebuch.core.domain.usecase.ReminderOccurrence
import com.iamapo.babytagebuch.core.domain.usecase.ReminderScheduleUseCase
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.datetime.LocalDate

data class SettingsUiState(
    val child: Child? = null,
    val reminderSettings: ReminderSettings = ReminderSettings.DEFAULT,
    /** What the platform should have scheduled as local notifications. */
    val upcomingReminders: List<ReminderOccurrence> = emptyList(),
    val isAppLockEnabled: Boolean = false,
)

class SettingsViewModel(
    childId: String,
    todayEpochDay: Long,
    childRepository: ChildRepository,
    private val settingsRepository: SettingsRepository,
    reminderSchedule: ReminderScheduleUseCase,
) : BaseViewModel<SettingsUiState>(SettingsUiState()) {
    init {
        scope.launch {
            combine(
                childRepository.observeChildren(),
                settingsRepository.observeReminderSettings(),
                settingsRepository.observeAppLockEnabled(),
            ) { children, reminderSettings, isAppLockEnabled ->
                val child = children.firstOrNull { it.id == childId }
                SettingsUiState(
                    child = child,
                    reminderSettings = reminderSettings,
                    upcomingReminders = child?.birthDate?.let {
                        reminderSchedule(it, LocalDate.fromEpochDays(todayEpochDay), reminderSettings)
                    }.orEmpty(),
                    isAppLockEnabled = isAppLockEnabled,
                )
            }.collect { newState -> setState { newState } }
        }
    }

    fun setReminderEnabled(isEnabled: Boolean) = updateReminder { copy(isEnabled = isEnabled) }

    fun setReminderTime(
        hour: Int,
        minute: Int,
    ) = updateReminder { copy(hour = hour, minute = minute) }

    fun setWeeklyUntilThreeMonths(isEnabled: Boolean) = updateReminder { copy(isWeeklyUntilThreeMonths = isEnabled) }

    fun setAppLockEnabled(isEnabled: Boolean) {
        scope.launch { settingsRepository.setAppLockEnabled(isEnabled) }
    }

    private fun updateReminder(change: ReminderSettings.() -> ReminderSettings) {
        val updated = currentState.reminderSettings.change()
        scope.launch { settingsRepository.saveReminderSettings(updated) }
    }
}
