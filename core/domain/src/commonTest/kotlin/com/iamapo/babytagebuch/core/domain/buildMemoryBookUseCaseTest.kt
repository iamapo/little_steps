package com.iamapo.babytagebuch.core.domain

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.usecase.BuildMemoryBookUseCase
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.atStartOfDayIn
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.time.ExperimentalTime

@OptIn(ExperimentalTime::class)
class BuildMemoryBookUseCaseTest {
    private val zone = TimeZone.UTC
    private val child = Child("c", "Mia", LocalDate(2026, 1, 15).toEpochDays(), 0)

    private fun entry(
        id: String,
        date: LocalDate,
        type: EntryType,
        isMonthly: Boolean = false,
    ) = Entry(
        id = id,
        childId = "c",
        type = type,
        occurredAt = date.atStartOfDayIn(zone).toEpochMilliseconds(),
        title = id,
        note = "",
        isMonthlyPhoto = isMonthly,
        weightGrams = if (type == EntryType.MEASUREMENT) 4000 else null,
        heightMm = null,
        headCircumferenceMm = null,
        updatedAt = 0,
        photos = if (type == EntryType.PHOTO) listOf(Photo("p$id", "c", id, "$id.heic", 0, 0)) else emptyList(),
    )

    @Test
    fun groupsByLifeMonthAndPrefersMonthlyPhoto() {
        val entries = listOf(
            entry("a", LocalDate(2026, 1, 20), EntryType.PHOTO),
            entry("b", LocalDate(2026, 2, 14), EntryType.PHOTO, isMonthly = true),
            entry("m", LocalDate(2026, 2, 1), EntryType.MILESTONE),
            entry("w", LocalDate(2026, 2, 15), EntryType.MEASUREMENT),
        )
        val pages = BuildMemoryBookUseCase()(child, entries, 0, 2, zone)
        assertEquals(3, pages.size)
        assertEquals("b.heic", pages[0].monthlyPhoto?.fileName)
        assertEquals(listOf("m"), pages[0].milestones.map { it.id })
        assertEquals("w", pages[1].latestMeasurement?.id)
        assertNull(pages[2].monthlyPhoto)
        assertEquals(LocalDate(2026, 3, 15).toEpochDays(), pages[2].monthStartEpochDay)
    }
}
