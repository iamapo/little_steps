package com.iamapo.babytagebuch.feature.diary

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.SettingsRepository
import com.iamapo.babytagebuch.core.domain.usecase.PurgeDeletedEntriesUseCase
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

data class AppUiState(
    val isLoading: Boolean = true,
    val children: List<Child> = emptyList(),
    /** Child shown in the UI. Null → onboarding. */
    val child: Child? = null,
    val isAppLockEnabled: Boolean = false,
)

class AppViewModel(
    childRepository: ChildRepository,
    private val settingsRepository: SettingsRepository,
    private val purgeDeletedEntries: PurgeDeletedEntriesUseCase,
) : BaseViewModel<AppUiState>(AppUiState()) {
    init {
        scope.launch {
            combine(
                childRepository.observeChildren(),
                settingsRepository.observeSelectedChildId(),
                settingsRepository.observeAppLockEnabled(),
            ) { children, selectedId, isAppLockEnabled ->
                AppUiState(
                    isLoading = false,
                    children = children,
                    child = children.firstOrNull { it.id == selectedId } ?: children.firstOrNull(),
                    isAppLockEnabled = isAppLockEnabled,
                )
            }.collect { newState -> setState { newState } }
        }
    }

    fun selectChild(childId: String) {
        scope.launch { settingsRepository.setSelectedChildId(childId) }
    }

    /** Purges "Zuletzt gelöscht" items older than 30 days. @return photo files to delete. */
    suspend fun purgeExpired(): List<String> = purgeDeletedEntries()
}
