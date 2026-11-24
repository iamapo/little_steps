package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.DiarySnapshot
import com.iamapo.babytagebuch.core.domain.repository.BackupRepository
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway

class MergeBackupUseCase(
    private val backupRepository: BackupRepository,
    private val cloudSyncGateway: CloudSyncGateway,
) {
    /** @return number of imported records. */
    suspend operator fun invoke(snapshot: DiarySnapshot): Int {
        val count = backupRepository.merge(snapshot)
        if (count > 0) {
            cloudSyncGateway.localChangesAvailable()
        }
        return count
    }
}
