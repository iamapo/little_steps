package com.iamapo.babytagebuch.core.domain

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.PurgeResult
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.repository.NoOpCloudSyncGateway
import com.iamapo.babytagebuch.core.domain.usecase.EntryValidation
import com.iamapo.babytagebuch.core.domain.usecase.SaveEntryUseCase
import com.iamapo.babytagebuch.core.domain.util.shouldApplyIncoming
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SaveEntryUseCaseTest {
    private val saved = mutableListOf<Entry>()
    private val repository = object : EntryRepository {
        override fun observeEntries(childId: String): Flow<List<Entry>> = emptyFlow()
        override fun observeDeletedEntries(childId: String): Flow<List<Entry>> = emptyFlow()
        override suspend fun entry(id: String): Entry? = null
        override suspend fun save(entry: Entry) {
            saved += entry
        }
        override suspend fun purgeDeleted(deletedBefore: Long) = PurgeResult(emptyList(), emptyList())
    }
    private val useCase = SaveEntryUseCase(repository, NoOpCloudSyncGateway) { 42 }

    private fun entry(type: EntryType) = Entry("e", "c", type, 0, "", "", true, null, null, null, 0)

    @Test
    fun rejectsIncompleteEntries() = runTest {
        assertEquals(EntryValidation.MISSING_PHOTO, useCase(entry(EntryType.PHOTO)))
        assertEquals(EntryValidation.MISSING_TITLE, useCase(entry(EntryType.MILESTONE)))
        assertEquals(EntryValidation.MISSING_MEASUREMENT, useCase(entry(EntryType.MEASUREMENT)))
        assertEquals(
            EntryValidation.INVALID_MEASUREMENT,
            useCase(entry(EntryType.MEASUREMENT).copy(weightGrams = -1)),
        )
        assertEquals(EntryValidation.MISSING_NOTE, useCase(entry(EntryType.NOTE).copy(note = "  ")))
        assertTrue(saved.isEmpty())
    }

    @Test
    fun noteNeedsTextOrDrawing() = runTest {
        assertEquals(EntryValidation.VALID, useCase(entry(EntryType.NOTE).copy(note = "Hallo")))
        assertEquals(EntryValidation.VALID, useCase(entry(EntryType.NOTE).copy(drawing = "abc")))
    }

    @Test
    fun savesTrimmedEntryWithTimestamp() = runTest {
        val result = useCase(entry(EntryType.MILESTONE).copy(title = "  Erstes Lächeln "))
        assertEquals(EntryValidation.VALID, result)
        assertEquals("Erstes Lächeln", saved.single().title)
        assertEquals(42, saved.single().updatedAt)
        assertFalse(saved.single().isMonthlyPhoto)
    }

    @Test
    fun lastWriteWins() {
        assertTrue(shouldApplyIncoming(null, 1))
        assertTrue(shouldApplyIncoming(1, 2))
        assertFalse(shouldApplyIncoming(2, 2))
        assertFalse(shouldApplyIncoming(3, 2))
    }
}
