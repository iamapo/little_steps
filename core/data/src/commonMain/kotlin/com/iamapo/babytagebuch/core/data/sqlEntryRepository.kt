package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToList
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.data.db.EntryEntity
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.PurgeResult
import com.iamapo.babytagebuch.core.domain.model.RecordKind
import com.iamapo.babytagebuch.core.domain.model.SyncChange
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.withContext

internal class SqlEntryRepository(
    private val database: DiaryDatabase,
    private val dispatcher: CoroutineDispatcher,
) : EntryRepository {
    override fun observeEntries(childId: String): Flow<List<Entry>> =
        withPhotos(childId, database.entryEntityQueries.selectActive(childId, ::EntryEntity).asFlow().mapToList(dispatcher))

    override fun observeDeletedEntries(childId: String): Flow<List<Entry>> =
        withPhotos(childId, database.entryEntityQueries.selectDeleted(childId, ::EntryEntity).asFlow().mapToList(dispatcher))

    // Deleted entries keep their (active) photos, so one photo query serves both lists.
    private fun withPhotos(
        childId: String,
        entries: Flow<List<EntryEntity>>,
    ): Flow<List<Entry>> {
        val photos = database.photoEntityQueries.selectActiveByChild(childId).asFlow().mapToList(dispatcher)
        return combine(entries, photos) { entryRows, photoRows ->
            val photosByOwnerMap = photoRows.map { it.toDomain() }.groupBy { it.ownerId }
            entryRows.map { it.toDomain(photosByOwnerMap[it.id].orEmpty()) }
        }
    }

    override suspend fun entry(id: String): Entry? = withContext(dispatcher) {
        val photos = database.photoEntityQueries.selectActiveByOwner(id).executeAsList().map { it.toDomain() }
        database.entryEntityQueries.selectById(id).executeAsOneOrNull()?.toDomain(photos)
    }

    override suspend fun save(entry: Entry) = withContext(dispatcher) {
        database.transaction {
            database.entryEntityQueries.upsert(entry.toEntity(isDirty = true))
            val keptIdSet = entry.photos.map { it.id }.toSet()
            database.photoEntityQueries.selectActiveByOwner(entry.id).executeAsList()
                .filter { it.id !in keptIdSet }
                .forEach { database.photoEntityQueries.softDelete(now = entry.updatedAt, id = it.id) }
            entry.photos.forEach { photo ->
                val existing = database.photoEntityQueries.selectById(photo.id).executeAsOneOrNull()?.toDomain()
                // Unchanged photos stay clean so their asset is not uploaded again.
                if (existing == null || existing.copy(updatedAt = 0) != photo.copy(updatedAt = 0)) {
                    database.photoEntityQueries.upsert(photo.toEntity(isDirty = true))
                }
            }
        }
    }

    override suspend fun purgeDeleted(deletedBefore: Long): PurgeResult = withContext(dispatcher) {
        database.transactionWithResult {
            val photos = database.photoEntityQueries.selectPurgeable(deletedBefore).executeAsList()
            val entries = database.entryEntityQueries.selectPurgeable(deletedBefore).executeAsList()
            photos.forEach { database.photoEntityQueries.deleteById(it.id) }
            entries.forEach { database.entryEntityQueries.deleteById(it.id) }
            PurgeResult(
                fileNames = photos.map { it.fileName },
                records = photos.map { SyncChange(RecordKind.PHOTO, it.id, it.childId) } +
                    entries.map { SyncChange(RecordKind.ENTRY, it.id, it.childId) },
            )
        }
    }
}
