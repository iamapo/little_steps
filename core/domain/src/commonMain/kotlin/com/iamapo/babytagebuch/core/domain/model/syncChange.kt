package com.iamapo.babytagebuch.core.domain.model

enum class RecordKind {
    CHILD,
    ENTRY,
    PHOTO,
}

/** A locally changed record that still has to be uploaded. */
data class SyncChange(
    val kind: RecordKind,
    val id: String,
    val childId: String,
)
