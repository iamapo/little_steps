package com.iamapo.babytagebuch.core.data

import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.model.DiarySnapshot
import com.iamapo.babytagebuch.core.domain.repository.BackupRepository
import com.iamapo.babytagebuch.core.domain.util.shouldApplyIncoming
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.withContext

internal class SqlBackupRepository(
    private val database: DiaryDatabase,
    private val dispatcher: CoroutineDispatcher,
) : BackupRepository {
    override suspend fun snapshot(): DiarySnapshot = withContext(dispatcher) {
        DiarySnapshot(
            children = database.childEntityQueries.selectAll().executeAsList().map { it.toDomain() },
            entries = database.entryEntityQueries.selectAll().executeAsList().map { it.toDomain() },
            photos = database.photoEntityQueries.selectAll().executeAsList().map { it.toDomain() },
        )
    }

    override suspend fun merge(snapshot: DiarySnapshot): Int = withContext(dispatcher) {
        database.transactionWithResult {
            var count = 0
            snapshot.children.forEach { child ->
                val local = database.childEntityQueries.selectById(child.id).executeAsOneOrNull()
                if (shouldApplyIncoming(local?.updatedAt, child.updatedAt)) {
                    database.childEntityQueries.upsert(child.toEntity(isDirty = true))
                    count++
                }
            }
            snapshot.entries.forEach { entry ->
                val local = database.entryEntityQueries.selectById(entry.id).executeAsOneOrNull()
                if (shouldApplyIncoming(local?.updatedAt, entry.updatedAt)) {
                    database.entryEntityQueries.upsert(entry.toEntity(isDirty = true))
                    count++
                }
            }
            snapshot.photos.forEach { photo ->
                val local = database.photoEntityQueries.selectById(photo.id).executeAsOneOrNull()
                if (shouldApplyIncoming(local?.updatedAt, photo.updatedAt)) {
                    database.photoEntityQueries.upsert(photo.toEntity(isDirty = true))
                    count++
                }
            }
            count
        }
    }

    override suspend fun deleteAll() = withContext(dispatcher) {
        database.transaction {
            database.photoEntityQueries.deleteAll()
            database.entryEntityQueries.deleteAll()
            database.childEntityQueries.deleteAll()
            database.settingEntityQueries.deleteAll()
        }
    }
}
