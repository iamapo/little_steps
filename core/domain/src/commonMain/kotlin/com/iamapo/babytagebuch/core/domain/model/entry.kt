package com.iamapo.babytagebuch.core.domain.model

/**
 * One diary entry. Measurement values are integers in grams / millimetres to avoid rounding errors.
 * [photos] is filled for UI use; sync treats photos as separate records.
 */
data class Entry(
    val id: String,
    val childId: String,
    val type: EntryType,
    val occurredAt: Long,
    val title: String,
    val note: String,
    val isMonthlyPhoto: Boolean,
    val weightGrams: Int?,
    val heightMm: Int?,
    val headCircumferenceMm: Int?,
    val updatedAt: Long,
    val deletedAt: Long? = null,
    val photos: List<Photo> = emptyList(),
    /** Handwritten note as Base64 of the platform drawing data (PencilKit on iOS), null if none. */
    val drawing: String? = null,
)
