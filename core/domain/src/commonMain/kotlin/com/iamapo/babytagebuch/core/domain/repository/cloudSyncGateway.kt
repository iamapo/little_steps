package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.SyncChange

/**
 * Platform sync engine (iOS: CKSyncEngine in Swift). Use cases notify it after local writes;
 * the engine pulls the actual changes through [SyncRepository].
 */
interface CloudSyncGateway {
    fun localChangesAvailable()

    /** Records were hard-deleted locally and must be deleted remotely too. */
    fun recordsPurged(records: List<SyncChange>)
}

/** Used until the platform registers its gateway, and on platforms without cloud sync. */
object NoOpCloudSyncGateway : CloudSyncGateway {
    override fun localChangesAvailable() = Unit

    override fun recordsPurged(records: List<SyncChange>) = Unit
}
