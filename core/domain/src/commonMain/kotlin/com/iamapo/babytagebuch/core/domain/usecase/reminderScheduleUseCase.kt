package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.ReminderSettings
import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.plus

data class ReminderOccurrence(
    val epochDay: Long,
    val isMonthly: Boolean,
    /** Life month (monthly) or life week (weekly) that is completed on that day. */
    val number: Int,
)

/** Computes the upcoming photo reminders; the platform schedules them as local notifications. */
class ReminderScheduleUseCase {
    operator fun invoke(
        birthDate: LocalDate,
        today: LocalDate,
        settings: ReminderSettings,
        limit: Int = DEFAULT_LIMIT,
    ): List<ReminderOccurrence> {
        if (!settings.isEnabled) {
            return emptyList()
        }
        val monthlies = (1..MAX_MONTHS).map { month ->
            ReminderOccurrence(
                epochDay = birthDate.plus(DatePeriod(months = month)).toEpochDays(),
                isMonthly = true,
                number = month,
            )
        }
        val monthlyDaySet = monthlies.map { it.epochDay }.toSet()
        val weeklyEnd = birthDate.plus(DatePeriod(months = 3)).toEpochDays()
        val weeklies = if (settings.isWeeklyUntilThreeMonths) {
            generateSequence(1) { it + 1 }
                .map { week ->
                    ReminderOccurrence(
                        epochDay = birthDate.toEpochDays() + week * 7L,
                        isMonthly = false,
                        number = week,
                    )
                }
                .takeWhile { it.epochDay < weeklyEnd }
                .filter { it.epochDay !in monthlyDaySet }
                .toList()
        } else {
            emptyList()
        }
        return (monthlies + weeklies)
            .filter { it.epochDay >= today.toEpochDays() }
            .sortedBy { it.epochDay }
            .take(limit)
    }

    companion object {
        // iOS allows 64 pending notifications; 20 leaves room and is refreshed on every app start.
        const val DEFAULT_LIMIT = 20
        private const val MAX_MONTHS = 36
    }
}
