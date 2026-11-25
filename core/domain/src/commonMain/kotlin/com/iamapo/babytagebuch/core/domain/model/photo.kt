package com.iamapo.babytagebuch.core.domain.model

/**
 * Reference to an original image file stored by the platform.
 * [ownerId] is an entry id, or a child id for the profile photo.
 */
data class Photo(
    val id: String,
    val childId: String,
    val ownerId: String,
    val fileName: String,
    val sortIndex: Int,
    val updatedAt: Long,
    val deletedAt: Long? = null,
    /** Capture location (WGS84) from the photo library, null if unknown. */
    val latitude: Double? = null,
    val longitude: Double? = null,
)
