package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.util.NowProvider

enum class EntryValidation {
    VALID,
    MISSING_PHOTO,
    MISSING_TITLE,
    MISSING_MEASUREMENT,
    MISSING_NOTE,
    INVALID_MEASUREMENT,
}

class SaveEntryUseCase(
    private val entryRepository: EntryRepository,
    private val cloudSyncGateway: CloudSyncGateway,
    private val nowProvider: NowProvider,
) {
    fun validate(entry: Entry): EntryValidation {
        val measurements = listOfNotNull(
            entry.weightGrams,
            entry.heightMm,
            entry.headCircumferenceMm,
        )
        return when {
            measurements.any { it <= 0 } -> EntryValidation.INVALID_MEASUREMENT
            entry.type == EntryType.PHOTO && entry.photos.isEmpty() -> EntryValidation.MISSING_PHOTO
            entry.type == EntryType.MILESTONE && entry.title.isBlank() -> EntryValidation.MISSING_TITLE
            entry.type == EntryType.MEASUREMENT && measurements.isEmpty() -> EntryValidation.MISSING_MEASUREMENT
            entry.type == EntryType.NOTE && entry.note.isBlank() && entry.drawing == null -> EntryValidation.MISSING_NOTE
            else -> EntryValidation.VALID
        }
    }

    /** Saves a valid entry and returns [EntryValidation.VALID], otherwise returns the problem without saving. */
    suspend operator fun invoke(entry: Entry): EntryValidation {
        val validation = validate(entry)
        if (validation != EntryValidation.VALID) {
            return validation
        }
        val now = nowProvider.nowMillis()
        val photos = entry.photos.mapIndexed { index, photo ->
            photo.copy(
                ownerId = entry.id,
                childId = entry.childId,
                sortIndex = index,
                updatedAt = now,
            )
        }
        entryRepository.save(
            entry.copy(
                title = entry.title.trim(),
                note = entry.note.trim(),
                isMonthlyPhoto = entry.type == EntryType.PHOTO && entry.isMonthlyPhoto,
                updatedAt = now,
                photos = photos,
            ),
        )
        cloudSyncGateway.localChangesAvailable()
        return EntryValidation.VALID
    }
}
