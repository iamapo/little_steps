package com.iamapo.babytagebuch.core.domain.model

/** Records removed for good: their files must be deleted and the cloud copies removed. */
data class PurgeResult(
    val fileNames: List<String>,
    val records: List<SyncChange>,
)
