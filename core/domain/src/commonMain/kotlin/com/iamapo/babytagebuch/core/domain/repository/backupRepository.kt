package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.DiarySnapshot

interface BackupRepository {
    /** Everything incl. tombstones. */
    suspend fun snapshot(): DiarySnapshot

    /**
     * Merges imported records: unknown or newer records are written and marked dirty, older ones are skipped.
     * @return number of records written.
     */
    suspend fun merge(snapshot: DiarySnapshot): Int

    /** Removes every record and setting – the database is fresh afterwards. Photo files are handled by the platform. */
    suspend fun deleteAll()
}
