package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.coroutines.asFlow
import app.cash.sqldelight.coroutines.mapToList
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext

internal class SqlChildRepository(
    private val database: DiaryDatabase,
    private val dispatcher: CoroutineDispatcher,
) : ChildRepository {
    override fun observeChildren(): Flow<List<Child>> =
        database.childEntityQueries.selectActive().asFlow().mapToList(dispatcher).map { rows ->
            rows.map { it.toDomain() }
        }

    override fun observeProfilePhoto(childId: String): Flow<Photo?> =
        database.photoEntityQueries.selectActiveByOwner(childId).asFlow().mapToList(dispatcher).map { rows ->
            rows.firstOrNull()?.toDomain()
        }

    override suspend fun save(child: Child) = withContext(dispatcher) {
        database.childEntityQueries.upsert(child.toEntity(isDirty = true))
        Unit
    }

    override suspend fun saveProfilePhoto(photo: Photo) = withContext(dispatcher) {
        database.transaction {
            database.photoEntityQueries.selectActiveByOwner(photo.ownerId).executeAsList().forEach { old ->
                database.photoEntityQueries.softDelete(now = photo.updatedAt, id = old.id)
            }
            database.photoEntityQueries.upsert(photo.toEntity(isDirty = true))
        }
    }
}
