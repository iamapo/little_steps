package com.iamapo.babytagebuch.core.domain

import com.iamapo.babytagebuch.core.domain.model.ReminderSettings
import com.iamapo.babytagebuch.core.domain.usecase.ReminderScheduleUseCase
import kotlinx.datetime.LocalDate
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ReminderScheduleUseCaseTest {
    private val useCase = ReminderScheduleUseCase()
    private val enabled = ReminderSettings.DEFAULT.copy(isEnabled = true)

    @Test
    fun monthlyReminderClampsToMonthEnd() {
        val birth = LocalDate(2026, 1, 31)
        val result = useCase(birth, birth, enabled, limit = 3)
        assertEquals(
            listOf(LocalDate(2026, 2, 28), LocalDate(2026, 3, 31), LocalDate(2026, 4, 30)),
            result.map { LocalDate.fromEpochDays(it.epochDay) },
        )
        assertEquals(listOf(1, 2, 3), result.map { it.number })
    }

    @Test
    fun weeklyRemindersStopAfterThreeMonthsAndSkipMonthlyDays() {
        val birth = LocalDate(2026, 3, 1)
        val result = useCase(birth, birth, enabled.copy(isWeeklyUntilThreeMonths = true), limit = 100)
        val weeklies = result.filter { !it.isMonthly }
        assertTrue(weeklies.all { LocalDate.fromEpochDays(it.epochDay) < LocalDate(2026, 6, 1) })
        assertEquals(13, weeklies.size)
        assertEquals(result.map { it.epochDay }.toSet().size, result.size)
    }

    @Test
    fun pastAndDisabledRemindersAreSkipped() {
        val birth = LocalDate(2026, 1, 10)
        assertEquals(emptyList(), useCase(birth, birth, ReminderSettings.DEFAULT))
        val result = useCase(birth, LocalDate(2026, 5, 10), enabled, limit = 1)
        assertEquals(4, result.single().number)
    }
}
