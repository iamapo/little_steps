package com.iamapo.babytagebuch.core.domain.model

data class ReminderSettings(
    val isEnabled: Boolean,
    val hour: Int,
    val minute: Int,
    /** Additional weekly reminder until the child is three months old. */
    val isWeeklyUntilThreeMonths: Boolean,
) {
    companion object {
        val DEFAULT = ReminderSettings(
            isEnabled = false,
            hour = 10,
            minute = 0,
            isWeeklyUntilThreeMonths = false,
        )
    }
}
