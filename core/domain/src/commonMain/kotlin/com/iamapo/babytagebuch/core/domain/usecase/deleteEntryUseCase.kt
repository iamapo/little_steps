package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.util.NowProvider

/** Soft delete / restore. Photos keep their own state and follow the entry. */
class DeleteEntryUseCase(
    private val entryRepository: EntryRepository,
    private val cloudSyncGateway: CloudSyncGateway,
    private val nowProvider: NowProvider,
) {
    suspend fun delete(entryId: String) {
        setDeletedAt(entryId, nowProvider.nowMillis())
    }

    suspend fun restore(entryId: String) {
        setDeletedAt(entryId, null)
    }

    private suspend fun setDeletedAt(
        entryId: String,
        deletedAt: Long?,
    ) {
        val entry = entryRepository.entry(entryId) ?: return
        entryRepository.save(entry.copy(updatedAt = nowProvider.nowMillis(), deletedAt = deletedAt))
        cloudSyncGateway.localChangesAvailable()
    }
}
