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

    @Test
    fun picksFourExtraPhotosSpreadOverTheMonthAndCollectsNotes() {
        val photoEntries = (1..8).map { day -> entry("d$day", LocalDate(2026, 1, 15 + day), EntryType.PHOTO) }
        val entries = photoEntries + entry("n", LocalDate(2026, 1, 20), EntryType.NOTE)
        val page = BuildMemoryBookUseCase()(child, entries, 0, 0, zone).single()
        assertEquals("d1.heic", page.monthlyPhoto?.fileName)
        assertEquals(listOf("d2", "d3", "d5", "d7"), page.photos.map { it.ownerId })
        assertEquals(listOf("n"), page.notes.map { it.id })
    }

    @Test
    fun groupsEntriesBeforeBirthIntoTrimesters() {
        // Due 2026-01-20, so the last period started 2025-04-15.
        val pregnantChild = child.copy(dueDateEpochDay = LocalDate(2026, 1, 20).toEpochDays())
        val entries = listOf(
            entry("t1", LocalDate(2025, 5, 1), EntryType.MILESTONE),
            entry("t2", LocalDate(2025, 8, 1), EntryType.MILESTONE),
            entry("t3", LocalDate(2026, 1, 10), EntryType.MILESTONE),
            entry("m0", LocalDate(2026, 1, 20), EntryType.MILESTONE),
        )
        val pages = BuildMemoryBookUseCase()(pregnantChild, entries, -3, 0, zone)
        assertEquals(listOf(-3, -2, -1, 0), pages.map { it.lifeMonth })
        assertEquals(listOf("t1", "t2", "t3", "m0"), pages.map { it.milestones.single().id })
        assertEquals(LocalDate(2025, 7, 15).toEpochDays(), pages[1].monthStartEpochDay)
    }

    @Test
    fun skipsTrimestersWithoutDueDate() {
        val pages = BuildMemoryBookUseCase()(child, emptyList(), -3, 1, zone)
        assertEquals(listOf(0, 1), pages.map { it.lifeMonth })
    }
}
