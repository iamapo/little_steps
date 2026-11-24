package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.driver.native.inMemoryDriver
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.model.RecordKind
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SqlRepositoryTest {
    private val repositories = DataRepositories(inMemoryDriver(DiaryDatabase.Schema), Dispatchers.Default)

    private fun photo(id: String) = Photo(id, "c", "e", "$id.heic", 0, 1)

    private val entry = Entry(
        id = "e",
        childId = "c",
        type = EntryType.PHOTO,
        occurredAt = 0,
        title = "",
        note = "",
        isMonthlyPhoto = true,
        weightGrams = null,
        heightMm = null,
        headCircumferenceMm = null,
        updatedAt = 1,
        photos = listOf(photo("p1"), photo("p2")),
    )

    @Test
    fun saveRemovesDroppedPhotosAndSyncFlagsWork() = runTest {
        repositories.entryRepository.save(entry)
        repositories.entryRepository.save(entry.copy(updatedAt = 2, photos = listOf(photo("p1"))))
        val stored = repositories.entryRepository.observeEntries("c").first().single()
        assertEquals(listOf("p1"), stored.photos.map { it.id })

        val sync = repositories.syncRepository
        assertEquals(3, sync.pendingChanges().size)
        sync.markSynced(RecordKind.ENTRY, "e", updatedAt = 1)
        assertEquals(3, sync.pendingChanges().size, "stale markSynced must not clear the flag")
        sync.markSynced(RecordKind.ENTRY, "e", updatedAt = 2)
        assertEquals(2, sync.pendingChanges().size)
    }

    @Test
    fun remoteAppliesOnlyWhenNewerAndPurgeRemovesFiles() = runTest {
        repositories.entryRepository.save(entry.copy(updatedAt = 5))
        val sync = repositories.syncRepository
        assertFalse(sync.applyRemoteEntry(entry.copy(updatedAt = 4, title = "alt")))
        assertTrue(sync.applyRemoteEntry(entry.copy(updatedAt = 6, title = "neu", deletedAt = 6)))
        assertEquals("neu", repositories.entryRepository.observeDeletedEntries("c").first().single().title)

        val result = repositories.entryRepository.purgeDeleted(deletedBefore = 7)
        assertEquals(setOf("p1.heic", "p2.heic"), result.fileNames.toSet())
        assertEquals(3, result.records.size)
        assertTrue(repositories.backupRepository.snapshot().entries.isEmpty())
    }

    @Test
    fun importMergeKeepsNewerLocalData() = runTest {
        repositories.entryRepository.save(entry.copy(updatedAt = 5, title = "lokal"))
        val snapshot = repositories.backupRepository.snapshot()
        val imported = snapshot.copy(entries = snapshot.entries.map { it.copy(updatedAt = 4, title = "alt") })
        assertEquals(0, repositories.backupRepository.merge(imported.copy(photos = emptyList())))
        assertEquals("lokal", repositories.entryRepository.entry("e")?.title)
    }

    @Test
    fun deleteAllLeavesFreshDatabase() = runTest {
        repositories.entryRepository.save(entry)
        repositories.settingsRepository.setAppLockEnabled(true)
        repositories.backupRepository.deleteAll()
        val snapshot = repositories.backupRepository.snapshot()
        assertTrue(snapshot.entries.isEmpty() && snapshot.photos.isEmpty() && snapshot.children.isEmpty())
        assertFalse(repositories.settingsRepository.observeAppLockEnabled().first())
    }
}
