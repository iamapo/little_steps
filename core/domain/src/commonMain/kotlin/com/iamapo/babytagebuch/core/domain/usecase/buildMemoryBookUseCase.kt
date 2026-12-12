package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.MemoryBookPage
import com.iamapo.babytagebuch.core.domain.util.lifeMonth
import com.iamapo.babytagebuch.core.domain.util.lifeMonthStart
import com.iamapo.babytagebuch.core.domain.util.toLocalDate
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone
import kotlinx.datetime.daysUntil
import kotlinx.datetime.minus
import kotlinx.datetime.plus

/**
 * Groups entries into one double page per month of life for the PDF memory book.
 * Entries before birth go to the trimester pages (negative section indices), which need the due date.
 */
class BuildMemoryBookUseCase {
    operator fun invoke(
        child: Child,
        entries: List<Entry>,
        fromLifeMonth: Int,
        toLifeMonth: Int,
        timeZone: TimeZone = TimeZone.currentSystemDefault(),
    ): List<MemoryBookPage> {
        val birthDate = child.birthDate ?: return emptyList()
        // Pregnancy weeks count from the first day of the last period, 280 days before the due date.
        val lastPeriod = child.dueDateEpochDay?.let { LocalDate.fromEpochDays(it).minus(DatePeriod(days = 280)) }
        val firstMonth = if (lastPeriod == null) maxOf(fromLifeMonth, 0) else fromLifeMonth
        val entriesByMonthMap = entries
            .filter { it.deletedAt == null }
            .sortedBy { it.occurredAt }
            .groupBy { section(it.occurredAt.toLocalDate(timeZone), birthDate, lastPeriod) }
        return (firstMonth..toLifeMonth).map { month ->
            val monthEntries = entriesByMonthMap[month].orEmpty()
            val photoEntries = monthEntries.filter { it.type == EntryType.PHOTO && it.photos.isNotEmpty() }
            val photoEntry = photoEntries.lastOrNull { it.isMonthlyPhoto } ?: photoEntries.firstOrNull()
            val monthlyPhoto = photoEntry?.photos?.firstOrNull()
            val otherPhotos = monthEntries
                .flatMap { entry -> entry.photos.sortedBy { it.sortIndex } }
                .filter { it.deletedAt == null && it.id != monthlyPhoto?.id }
            MemoryBookPage(
                lifeMonth = month,
                monthStartEpochDay = sectionStart(month, birthDate, lastPeriod).toEpochDays(),
                monthlyPhoto = monthlyPhoto,
                latestMeasurement = monthEntries.lastOrNull { it.type == EntryType.MEASUREMENT },
                milestones = monthEntries.filter { it.type == EntryType.MILESTONE },
                photos = pickEvenly(otherPhotos, MAX_EXTRA_PHOTOS),
                notes = monthEntries.filter { it.type == EntryType.NOTE },
            )
        }
    }

    /** Life month, the trimester index before birth, or null before birth without a due date. */
    private fun section(
        date: LocalDate,
        birthDate: LocalDate,
        lastPeriod: LocalDate?,
    ): Int? {
        if (date >= birthDate) {
            return lifeMonth(birthDate, date)
        }
        val week = lastPeriod?.daysUntil(date)?.div(7) ?: return null
        val trimester = TRIMESTER_START_WEEKS.indexOfLast { week >= it }.coerceAtLeast(0)
        return MemoryBookPage.FIRST_TRIMESTER + trimester
    }

    private fun sectionStart(
        month: Int,
        birthDate: LocalDate,
        lastPeriod: LocalDate?,
    ): LocalDate {
        if (month >= 0 || lastPeriod == null) {
            return lifeMonthStart(birthDate, month.coerceAtLeast(0))
        }
        val startWeek = TRIMESTER_START_WEEKS[month - MemoryBookPage.FIRST_TRIMESTER]
        return lastPeriod.plus(DatePeriod(days = startWeek * 7))
    }

    /** Spreads the picks over the month instead of taking only its first days. */
    private fun <T> pickEvenly(
        items: List<T>,
        count: Int,
    ): List<T> {
        if (items.size <= count) {
            return items
        }
        return (0 until count).map { i -> items[i * items.size / count] }
    }

    private companion object {
        const val MAX_EXTRA_PHOTOS = 4

        /** Completed weeks at which each trimester starts: SSW 1, 14 and 28. */
        val TRIMESTER_START_WEEKS = listOf(0, 13, 27)
    }
}
