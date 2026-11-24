package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.util.NowProvider

/** Removes entries and photos that sat in "Zuletzt gelöscht" for [RETENTION_DAYS], locally and in the cloud. */
class PurgeDeletedEntriesUseCase(
    private val entryRepository: EntryRepository,
    private val cloudSyncGateway: CloudSyncGateway,
    private val nowProvider: NowProvider,
) {
    /** @return photo file names the platform should delete from disk. */
    suspend operator fun invoke(): List<String> {
        val result = entryRepository.purgeDeleted(nowProvider.nowMillis() - RETENTION_DAYS * DAY_MILLIS)
        if (result.records.isNotEmpty()) {
            cloudSyncGateway.recordsPurged(result.records)
        }
        return result.fileNames
    }

    companion object {
        const val RETENTION_DAYS = 30L
        private const val DAY_MILLIS = 24L * 60 * 60 * 1000
    }
}
