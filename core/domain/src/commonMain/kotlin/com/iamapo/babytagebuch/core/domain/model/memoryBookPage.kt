package com.iamapo.babytagebuch.core.domain.model

/** Content of one double page of the memory book: one month of life or one pregnancy trimester. */
data class MemoryBookPage(
    /** 0 = first month after birth; [FIRST_TRIMESTER]..-1 = 1st to 3rd trimester. */
    val lifeMonth: Int,
    val monthStartEpochDay: Long,
    val monthlyPhoto: Photo?,
    val latestMeasurement: Entry?,
    val milestones: List<Entry>,
    /** Further photos of the month besides [monthlyPhoto], chosen automatically, oldest first. */
    val photos: List<Photo> = emptyList(),
    /** Note entries (text and/or handwriting). */
    val notes: List<Entry> = emptyList(),
) {
    companion object {
        /** Section index of the 1st trimester; the 3rd trimester is -1. */
        const val FIRST_TRIMESTER = -3
    }
}
