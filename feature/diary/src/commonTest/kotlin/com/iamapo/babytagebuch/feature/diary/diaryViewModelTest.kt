package com.iamapo.babytagebuch.feature.diary

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.atStartOfDayIn
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.time.ExperimentalTime

@OptIn(ExperimentalTime::class)
class DiaryViewModelTest {
    private val child = Child("c", "Mia", LocalDate(2026, 1, 15).toEpochDays(), 0)

    private fun photoEntry(
        id: String,
        date: LocalDate,
    ) = Entry(
        id = id,
        childId = "c",
        type = EntryType.PHOTO,
        occurredAt = date.atStartOfDayIn(TimeZone.currentSystemDefault()).toEpochMilliseconds(),
        title = "",
        note = "",
        isMonthlyPhoto = true,
        weightGrams = null,
        heightMm = null,
        headCircumferenceMm = null,
        updatedAt = 0,
        photos = listOf(Photo("p$id", "c", id, "$id.heic", 0, 0)),
    )

    @Test
    fun groupsSectionsNewestFirstAndKeepsLatestMonthlyPhotoPerMonth() {
        val state = DiaryViewModel.buildState(
            child,
            null,
            listOf(
                photoEntry("a", LocalDate(2026, 1, 16)),
                photoEntry("b", LocalDate(2026, 2, 10)),
                photoEntry("c", LocalDate(2026, 2, 20)),
            ),
        )
        assertEquals(listOf(1, 0), state.sections.map { it.lifeMonth })
        assertEquals(listOf("c"), state.sections.first().entries.map { it.id })
        assertEquals(listOf(0 to "b", 1 to "c"), state.monthlyPhotos.map { it.lifeMonth to it.entry.id })
        assertEquals("c.heic", state.lastMonthlyPhoto?.fileName)
    }

    @Test
    fun groupsEntriesBeforeBirthIntoPregnancySectionAndKeepsBumpPhotosApart() {
        val state = DiaryViewModel.buildState(
            child,
            null,
            listOf(
                photoEntry("bump", LocalDate(2025, 12, 1)),
                photoEntry("a", LocalDate(2026, 1, 16)),
            ),
        )
        assertEquals(listOf(0, null), state.sections.map { it.lifeMonth })
        assertEquals(listOf(0 to "a"), state.monthlyPhotos.map { it.lifeMonth to it.entry.id })
        assertEquals("bump.heic", state.lastBumpPhoto?.fileName)
    }

    @Test
    fun unbornChildHasOnlyPregnancySection() {
        val unborn = Child("c", "", null, 0, dueDateEpochDay = LocalDate(2026, 6, 1).toEpochDays())
        val state = DiaryViewModel.buildState(unborn, null, listOf(photoEntry("bump", LocalDate(2026, 2, 1))))
        assertEquals(listOf<Int?>(null), state.sections.map { it.lifeMonth })
        assertEquals(emptyList(), state.monthlyPhotos)
    }
}
