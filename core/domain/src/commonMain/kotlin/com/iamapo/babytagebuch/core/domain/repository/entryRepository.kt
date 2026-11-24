package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.PurgeResult
import kotlinx.coroutines.flow.Flow

interface EntryRepository {
    /** Active entries incl. photos, newest first. */
    fun observeEntries(childId: String): Flow<List<Entry>>

    /** Soft-deleted entries incl. photos, most recently deleted first. */
    fun observeDeletedEntries(childId: String): Flow<List<Entry>>

    suspend fun entry(id: String): Entry?

    /** Saves the entry and its photos; photos missing from [Entry.photos] are soft-deleted. */
    suspend fun save(entry: Entry)

    /** Hard-deletes entries and photos soft-deleted before [deletedBefore]. */
    suspend fun purgeDeleted(deletedBefore: Long): PurgeResult
}
