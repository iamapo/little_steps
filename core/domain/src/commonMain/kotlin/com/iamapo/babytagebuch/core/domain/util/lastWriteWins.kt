package com.iamapo.babytagebuch.core.domain.util

/** Conflict rule for sync and import: the strictly newer record wins, ties keep the local one. */
fun shouldApplyIncoming(
    localUpdatedAt: Long?,
    incomingUpdatedAt: Long,
): Boolean = localUpdatedAt == null || incomingUpdatedAt > localUpdatedAt
