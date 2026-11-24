package com.iamapo.babytagebuch.core.data

import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.model.RecordKind
import com.iamapo.babytagebuch.core.domain.model.SyncChange
import com.iamapo.babytagebuch.core.domain.repository.SyncRepository
import com.iamapo.babytagebuch.core.domain.util.shouldApplyIncoming
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.withContext

internal class SqlSyncRepository(
    private val database: DiaryDatabase,
    private val dispatcher: CoroutineDispatcher,
) : SyncRepository {
    private val childQueries get() = database.childEntityQueries
    private val entryQueries get() = database.entryEntityQueries
    private val photoQueries get() = database.photoEntityQueries

    override suspend fun pendingChanges(): List<SyncChange> = withContext(dispatcher) {
        childQueries.selectDirty().executeAsList().map { SyncChange(RecordKind.CHILD, it, it) } +
            entryQueries.selectDirty().executeAsList().map { SyncChange(RecordKind.ENTRY, it.id, it.childId) } +
            photoQueries.selectDirty().executeAsList().map { SyncChange(RecordKind.PHOTO, it.id, it.childId) }
    }

    override suspend fun child(id: String): Child? = withContext(dispatcher) {
        childQueries.selectById(id).executeAsOneOrNull()?.toDomain()
    }

    override suspend fun entry(id: String): Entry? = withContext(dispatcher) {
        entryQueries.selectById(id).executeAsOneOrNull()?.toDomain()
    }

    override suspend fun photo(id: String): Photo? = withContext(dispatcher) {
        photoQueries.selectById(id).executeAsOneOrNull()?.toDomain()
    }

    override suspend fun markSynced(
        kind: RecordKind,
        id: String,
        updatedAt: Long,
    ) = withContext(dispatcher) {
        when (kind) {
            RecordKind.CHILD -> childQueries.markSynced(id, updatedAt)
            RecordKind.ENTRY -> entryQueries.markSynced(id, updatedAt)
            RecordKind.PHOTO -> photoQueries.markSynced(id, updatedAt)
        }
        Unit
    }

    override suspend fun markChildDirty(childId: String) = withContext(dispatcher) {
        database.transaction {
            childQueries.markDirty(childId)
            entryQueries.markChildDirty(childId)
            photoQueries.markChildDirty(childId)
        }
    }

    override suspend fun applyRemoteChild(child: Child): Boolean = withContext(dispatcher) {
        database.transactionWithResult {
            val local = childQueries.selectById(child.id).executeAsOneOrNull()
            shouldApplyIncoming(local?.updatedAt, child.updatedAt).also { apply ->
                if (apply) childQueries.upsert(child.toEntity(isDirty = false))
            }
        }
    }

    override suspend fun applyRemoteEntry(entry: Entry): Boolean = withContext(dispatcher) {
        database.transactionWithResult {
            val local = entryQueries.selectById(entry.id).executeAsOneOrNull()
            shouldApplyIncoming(local?.updatedAt, entry.updatedAt).also { apply ->
                if (apply) entryQueries.upsert(entry.toEntity(isDirty = false))
            }
        }
    }

    override suspend fun applyRemotePhoto(photo: Photo): Boolean = withContext(dispatcher) {
        database.transactionWithResult {
            val local = photoQueries.selectById(photo.id).executeAsOneOrNull()
            shouldApplyIncoming(local?.updatedAt, photo.updatedAt).also { apply ->
                if (apply) photoQueries.upsert(photo.toEntity(isDirty = false))
            }
        }
    }

    override suspend fun deleteLocally(
        kind: RecordKind,
        id: String,
    ): List<String> = withContext(dispatcher) {
        database.transactionWithResult {
            when (kind) {
                RecordKind.CHILD -> deleteChild(id)
                RecordKind.ENTRY -> {
                    val photos = photoQueries.selectByOwner(id).executeAsList()
                    photos.forEach { photoQueries.deleteById(it.id) }
                    entryQueries.deleteById(id)
                    photos.map { it.fileName }
                }
                RecordKind.PHOTO -> {
                    val fileName = photoQueries.selectById(id).executeAsOneOrNull()?.fileName
                    photoQueries.deleteById(id)
                    listOfNotNull(fileName)
                }
            }
        }
    }

    override suspend fun deleteChildLocally(childId: String): List<String> = withContext(dispatcher) {
        database.transactionWithResult { deleteChild(childId) }
    }

    private fun deleteChild(childId: String): List<String> {
        val fileNames = photoQueries.selectFileNamesByChild(childId).executeAsList()
        photoQueries.deleteByChild(childId)
        entryQueries.deleteByChild(childId)
        childQueries.deleteById(childId)
        return fileNames
    }
}
