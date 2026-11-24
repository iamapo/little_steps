package com.iamapo.babytagebuch.feature.diary

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.usecase.DeleteEntryUseCase
import com.iamapo.babytagebuch.core.domain.util.lifeMonthOrNull
import com.iamapo.babytagebuch.core.domain.util.toLocalDate
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

data class DiarySection(
    /** Null = pregnancy (entries before birth). */
    val lifeMonth: Int?,
    val entries: List<Entry>,
)

data class MonthlyPhoto(
    val lifeMonth: Int,
    val entry: Entry,
    val photo: Photo,
)

data class DiaryUiState(
    val child: Child? = null,
    val profilePhoto: Photo? = null,
    /** Newest month first. */
    val sections: List<DiarySection> = emptyList(),
    /** Oldest first, one per life month (latest monthly photo wins). */
    val monthlyPhotos: List<MonthlyPhoto> = emptyList(),
    /** Latest bump photo (monthly-photo flag on an entry before birth), used as camera overlay. */
    val lastBumpPhoto: Photo? = null,
) {
    val lastMonthlyPhoto: Photo? get() = monthlyPhotos.lastOrNull()?.photo
    val isEmpty: Boolean get() = sections.isEmpty()
}

class DiaryViewModel(
    childId: String,
    childRepository: ChildRepository,
    entryRepository: EntryRepository,
    private val deleteEntryUseCase: DeleteEntryUseCase,
) : BaseViewModel<DiaryUiState>(DiaryUiState()) {
    init {
        scope.launch {
            combine(
                childRepository.observeChildren(),
                childRepository.observeProfilePhoto(childId),
                entryRepository.observeEntries(childId),
            ) { children, profilePhoto, entries ->
                val child = children.firstOrNull { it.id == childId }
                if (child == null) {
                    DiaryUiState()
                } else {
                    buildState(child, profilePhoto, entries)
                }
            }.collect { newState -> setState { newState } }
        }
    }

    fun delete(entryId: String) {
        scope.launch { deleteEntryUseCase.delete(entryId) }
    }

    companion object {
        internal fun buildState(
            child: Child,
            profilePhoto: Photo?,
            entries: List<Entry>,
        ): DiaryUiState {
            val monthOf = { entry: Entry -> lifeMonthOrNull(child.birthDate, entry.occurredAt.toLocalDate()) }
            // Newest first, so the pregnancy section (null month) naturally comes last.
            val sections = entries
                .sortedByDescending { it.occurredAt }
                .groupBy(monthOf)
                .map { (month, monthEntries) -> DiarySection(month, monthEntries) }
            val (bumpPhotoEntries, monthlyPhotoEntries) = entries
                .filter { it.type == EntryType.PHOTO && it.isMonthlyPhoto && it.photos.isNotEmpty() }
                .sortedBy { it.occurredAt }
                .partition { monthOf(it) == null }
            val monthlyPhotos = monthlyPhotoEntries
                .groupBy { monthOf(it) ?: 0 }
                .map { (month, monthEntries) -> MonthlyPhoto(month, monthEntries.last(), monthEntries.last().photos.first()) }
                .sortedBy { it.lifeMonth }
            return DiaryUiState(
                child = child,
                profilePhoto = profilePhoto,
                sections = sections,
                monthlyPhotos = monthlyPhotos,
                lastBumpPhoto = bumpPhotoEntries.lastOrNull()?.photos?.first(),
            )
        }
    }
}
