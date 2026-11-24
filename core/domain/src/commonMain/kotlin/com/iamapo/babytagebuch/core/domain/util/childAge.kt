package com.iamapo.babytagebuch.core.domain.util

import kotlinx.datetime.DatePeriod
import kotlinx.datetime.LocalDate
import kotlinx.datetime.monthsUntil
import kotlinx.datetime.plus

// Age labels are formatted on the platform (iOS: DateComponentsFormatter) so they stay localizable.

/** Completed months of life at [date]; 0 during the first month. Negative before birth. */
fun lifeMonth(
    birthDate: LocalDate,
    date: LocalDate,
): Int = birthDate.monthsUntil(date)

/** Life month of [date], or null while pregnant (no birth date yet or [date] before birth). */
fun lifeMonthOrNull(
    birthDate: LocalDate?,
    date: LocalDate,
): Int? = birthDate?.let { lifeMonth(it, date) }?.takeIf { it >= 0 }

fun lifeMonthStart(
    birthDate: LocalDate,
    lifeMonth: Int,
): LocalDate = birthDate.plus(DatePeriod(months = lifeMonth))
