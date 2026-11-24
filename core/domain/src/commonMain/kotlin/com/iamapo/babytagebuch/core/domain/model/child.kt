package com.iamapo.babytagebuch.core.domain.model

import kotlinx.datetime.LocalDate

/**
 * A child whose diary is kept. Each child maps to its own (shareable) CloudKit zone.
 * Before birth [birthDateEpochDay] is null and [dueDateEpochDay] is set; at least one of both is always set.
 * Dates are days since 1970-01-01 – plain numbers keep Swift interop simple.
 */
data class Child(
    val id: String,
    /** May be blank while the baby is not born yet. */
    val name: String,
    val birthDateEpochDay: Long?,
    val updatedAt: Long,
    val deletedAt: Long? = null,
    /** Estimated due date, kept after birth so pregnancy weeks of earlier entries stay correct. */
    val dueDateEpochDay: Long? = null,
) {
    val birthDate: LocalDate? get() = birthDateEpochDay?.let(LocalDate::fromEpochDays)

    val isBorn: Boolean get() = birthDateEpochDay != null
}
