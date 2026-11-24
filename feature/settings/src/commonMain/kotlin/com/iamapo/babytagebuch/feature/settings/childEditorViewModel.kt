package com.iamapo.babytagebuch.feature.settings

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.usecase.SaveChildUseCase
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.launch

data class ChildEditorUiState(
    val name: String,
    val isBorn: Boolean,
    /** Only used when [isBorn]. */
    val birthDateEpochDay: Long,
    /** Required while not born, optional afterwards. */
    val dueDateEpochDay: Long?,
    /** Newly picked profile photo, written by the platform. */
    val newProfilePhotoFileName: String? = null,
    val isSaved: Boolean = false,
) {
    val canSave: Boolean get() = if (isBorn) name.isNotBlank() else dueDateEpochDay != null
}

/** Onboarding (existing == null) and editing of the child's base data, incl. "baby is born". */
class ChildEditorViewModel(
    private val existing: Child?,
    private val todayEpochDay: Long,
    private val saveChildUseCase: SaveChildUseCase,
) : BaseViewModel<ChildEditorUiState>(
    ChildEditorUiState(
        name = existing?.name.orEmpty(),
        isBorn = existing?.isBorn ?: true,
        birthDateEpochDay = existing?.birthDateEpochDay ?: todayEpochDay,
        dueDateEpochDay = existing?.dueDateEpochDay,
    ),
) {
    fun setName(name: String) = setState { copy(name = name) }

    /** Switching to "not born" pre-fills the due date so the state stays saveable. */
    fun setBorn(isBorn: Boolean) = setState {
        copy(isBorn = isBorn, dueDateEpochDay = if (isBorn) dueDateEpochDay else dueDateEpochDay ?: todayEpochDay)
    }

    fun setBirthDateEpochDay(epochDay: Long) = setState { copy(birthDateEpochDay = epochDay) }

    /** Null = unknown (only allowed after birth). */
    fun setDueDateEpochDay(epochDay: Long?) = setState { copy(dueDateEpochDay = epochDay) }

    fun setProfilePhoto(fileName: String) = setState { copy(newProfilePhotoFileName = fileName) }

    fun save() {
        val state = currentState
        scope.launch {
            val saved = saveChildUseCase(
                existing = existing,
                name = state.name,
                birthDateEpochDay = state.birthDateEpochDay.takeIf { state.isBorn },
                dueDateEpochDay = state.dueDateEpochDay,
                profilePhotoFileName = state.newProfilePhotoFileName,
            )
            setState { copy(isSaved = saved != null) }
        }
    }
}
