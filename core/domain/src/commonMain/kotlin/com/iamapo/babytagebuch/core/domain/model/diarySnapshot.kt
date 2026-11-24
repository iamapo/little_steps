package com.iamapo.babytagebuch.core.domain.model

/** Complete diary content incl. tombstones – used for backup export and import. */
data class DiarySnapshot(
    val children: List<Child>,
    val entries: List<Entry>,
    val photos: List<Photo>,
)
