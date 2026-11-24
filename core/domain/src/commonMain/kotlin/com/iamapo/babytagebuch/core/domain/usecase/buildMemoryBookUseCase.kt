package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.MemoryBookPage
import com.iamapo.babytagebuch.core.domain.util.lifeMonth
import com.iamapo.babytagebuch.core.domain.util.lifeMonthStart
import com.iamapo.babytagebuch.core.domain.util.toLocalDate
import kotlinx.datetime.TimeZone

/** Groups entries into one page per month of life for the PDF memory book. */
class BuildMemoryBookUseCase {
    operator fun invoke(
        child: Child,
        entries: List<Entry>,
        fromLifeMonth: Int,
        toLifeMonth: Int,
        timeZone: TimeZone = TimeZone.currentSystemDefault(),
    ): List<MemoryBookPage> {
        val birthDate = child.birthDate ?: return emptyList()
        val entriesByMonthMap = entries
            .filter { it.deletedAt == null }
            .sortedBy { it.occurredAt }
            .groupBy { lifeMonth(birthDate, it.occurredAt.toLocalDate(timeZone)) }
        return (fromLifeMonth..toLifeMonth).map { month ->
            val monthEntries = entriesByMonthMap[month].orEmpty()
            val photoEntries = monthEntries.filter { it.type == EntryType.PHOTO && it.photos.isNotEmpty() }
            val photoEntry = photoEntries.lastOrNull { it.isMonthlyPhoto } ?: photoEntries.firstOrNull()
            MemoryBookPage(
                lifeMonth = month,
                monthStartEpochDay = lifeMonthStart(birthDate, month).toEpochDays(),
                monthlyPhoto = photoEntry?.photos?.firstOrNull(),
                latestMeasurement = monthEntries.lastOrNull { it.type == EntryType.MEASUREMENT },
                milestones = monthEntries.filter { it.type == EntryType.MILESTONE },
            )
        }
    }
}
