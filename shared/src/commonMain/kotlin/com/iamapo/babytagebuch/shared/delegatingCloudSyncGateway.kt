package com.iamapo.babytagebuch.shared

import com.iamapo.babytagebuch.core.domain.model.SyncChange
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.repository.NoOpCloudSyncGateway

/** Lets the platform plug in its sync engine after the object graph exists (the engine needs the SyncRepository). */
internal class DelegatingCloudSyncGateway : CloudSyncGateway {
    var delegate: CloudSyncGateway = NoOpCloudSyncGateway

    override fun localChangesAvailable() = delegate.localChangesAvailable()

    override fun recordsPurged(records: List<SyncChange>) = delegate.recordsPurged(records)
}
