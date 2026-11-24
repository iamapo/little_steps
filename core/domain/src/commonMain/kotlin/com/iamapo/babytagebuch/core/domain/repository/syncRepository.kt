package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.model.RecordKind
import com.iamapo.babytagebuch.core.domain.model.SyncChange

/**
 * Record-level access for a sync backend (CloudKit today, own server later).
 * All reads include tombstones. Remote writes follow last-write-wins on `updatedAt`.
 */
interface SyncRepository {
    suspend fun pendingChanges(): List<SyncChange>

    suspend fun child(id: String): Child?

    /** Entry without photos. */
    suspend fun entry(id: String): Entry?

    suspend fun photo(id: String): Photo?

    /** Clears the dirty flag unless the record was changed again after [updatedAt]. */
    suspend fun markSynced(
        kind: RecordKind,
        id: String,
        updatedAt: Long,
    )

    /** Marks every record of a child dirty, e.g. after the CloudKit zone was recreated. */
    suspend fun markChildDirty(childId: String)

    /** @return true if the remote record was newer and applied. */
    suspend fun applyRemoteChild(child: Child): Boolean

    suspend fun applyRemoteEntry(entry: Entry): Boolean

    suspend fun applyRemotePhoto(photo: Photo): Boolean

    /** Remote hard delete. @return photo file names that are no longer referenced. */
    suspend fun deleteLocally(
        kind: RecordKind,
        id: String,
    ): List<String>

    /** The whole zone of a child is gone (share left/stopped). @return orphaned photo file names. */
    suspend fun deleteChildLocally(childId: String): List<String>
}
