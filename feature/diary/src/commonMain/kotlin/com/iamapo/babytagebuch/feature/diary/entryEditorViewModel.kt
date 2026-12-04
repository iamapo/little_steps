package com.iamapo.babytagebuch.feature.diary

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.usecase.EntryValidation
import com.iamapo.babytagebuch.core.domain.usecase.SaveEntryUseCase
import com.iamapo.babytagebuch.core.domain.util.IdGenerator
import com.iamapo.babytagebuch.core.domain.util.NowProvider
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.launch

data class EntryEditorUiState(
    val entry: Entry,
    val isNew: Boolean,
    val isLoading: Boolean,
    val validation: EntryValidation = EntryValidation.VALID,
    val isSaved: Boolean = false,
)

/** Create or edit one entry. Photo files are written by the platform before [addPhoto] is called. */
class EntryEditorViewModel(
    childId: String,
    entryId: String?,
    type: EntryType,
    private val entryRepository: EntryRepository,
    private val saveEntryUseCase: SaveEntryUseCase,
    private val idGenerator: IdGenerator,
    private val nowProvider: NowProvider,
) : BaseViewModel<EntryEditorUiState>(
    EntryEditorUiState(
        entry = Entry(
            id = entryId ?: idGenerator.newId(),
            childId = childId,
            type = type,
            occurredAt = nowProvider.nowMillis(),
            title = "",
            note = "",
            isMonthlyPhoto = false,
            weightGrams = null,
            heightMm = null,
            headCircumferenceMm = null,
            updatedAt = 0,
        ),
        isNew = entryId == null,
        isLoading = entryId != null,
    ),
) {
    private val addedFileNameSet = mutableSetOf<String>()

    init {
        if (entryId != null) {
            scope.launch {
                val stored = entryRepository.entry(entryId)
                setState { copy(entry = stored ?: entry, isLoading = false) }
            }
        }
    }

    private fun edit(change: Entry.() -> Entry) {
        setState { copy(entry = entry.change(), validation = EntryValidation.VALID) }
    }

    fun setOccurredAt(millis: Long) = edit { copy(occurredAt = millis) }

    fun setTitle(title: String) = edit { copy(title = title) }

    fun setNote(note: String) = edit { copy(note = note) }

    fun setMonthlyPhoto(isMonthlyPhoto: Boolean) = edit { copy(isMonthlyPhoto = isMonthlyPhoto) }

    /** Null clears the value. */
    fun setWeightGrams(grams: Int?) = edit { copy(weightGrams = grams) }

    fun setHeightMm(millimetres: Int?) = edit { copy(heightMm = millimetres) }

    fun setHeadCircumferenceMm(millimetres: Int?) = edit { copy(headCircumferenceMm = millimetres) }

    /** Base64 drawing data; null removes the handwritten note. */
    fun setDrawing(drawing: String?) = edit { copy(drawing = drawing) }

    fun addPhoto(
        fileName: String,
        latitude: Double?,
        longitude: Double?,
    ) {
        addedFileNameSet += fileName
        edit {
            copy(
                photos = photos + Photo(
                    id = idGenerator.newId(),
                    childId = childId,
                    ownerId = id,
                    fileName = fileName,
                    sortIndex = photos.size,
                    updatedAt = 0,
                    latitude = latitude,
                    longitude = longitude,
                ),
            )
        }
    }

    fun removePhoto(photoId: String) = edit { copy(photos = photos.filterNot { it.id == photoId }) }

    fun save() {
        scope.launch {
            val validation = saveEntryUseCase(currentState.entry)
            setState { copy(validation = validation, isSaved = validation == EntryValidation.VALID) }
        }
    }

    /**
     * Files the platform wrote for this editor that end up unreferenced: all new ones when cancelled,
     * new-but-removed ones after saving. Previously saved photos are cleaned up by the purge instead.
     */
    fun unusedFileNames(): List<String> {
        val state = currentState
        val referencedSet = if (state.isSaved) state.entry.photos.map { it.fileName }.toSet() else emptySet()
        return addedFileNameSet.filterNot { it in referencedSet }
    }
}
