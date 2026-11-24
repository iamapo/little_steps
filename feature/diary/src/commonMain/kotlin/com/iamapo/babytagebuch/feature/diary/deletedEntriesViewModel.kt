package com.iamapo.babytagebuch.feature.diary

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.usecase.DeleteEntryUseCase
import com.iamapo.babytagebuch.core.domain.usecase.PurgeDeletedEntriesUseCase
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.launch

data class DeletedEntriesUiState(
    val entries: List<Entry> = emptyList(),
    val retentionDays: Int = PurgeDeletedEntriesUseCase.RETENTION_DAYS.toInt(),
)

class DeletedEntriesViewModel(
    childId: String,
    entryRepository: EntryRepository,
    private val deleteEntryUseCase: DeleteEntryUseCase,
) : BaseViewModel<DeletedEntriesUiState>(DeletedEntriesUiState()) {
    init {
        scope.launch {
            entryRepository.observeDeletedEntries(childId).collect { entries ->
                setState { copy(entries = entries) }
            }
        }
    }

    fun restore(entryId: String) {
        scope.launch { deleteEntryUseCase.restore(entryId) }
    }
}
