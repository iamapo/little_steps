package com.iamapo.babytagebuch.core.domain.model

/** Content of one PDF page: one month of life. */
data class MemoryBookPage(
    /** 0 = first month after birth. */
    val lifeMonth: Int,
    val monthStartEpochDay: Long,
    val monthlyPhoto: Photo?,
    val latestMeasurement: Entry?,
    val milestones: List<Entry>,
)
