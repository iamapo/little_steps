package com.iamapo.babytagebuch.core.domain

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.NoOpCloudSyncGateway
import com.iamapo.babytagebuch.core.domain.usecase.SaveChildUseCase
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull

class SaveChildUseCaseTest {
    private val repository = object : ChildRepository {
        override fun observeChildren(): Flow<List<Child>> = emptyFlow()
        override fun observeProfilePhoto(childId: String): Flow<Photo?> = emptyFlow()
        override suspend fun save(child: Child) = Unit
        override suspend fun saveProfilePhoto(photo: Photo) = Unit
    }
    private val useCase = SaveChildUseCase(repository, NoOpCloudSyncGateway, { 42 }, { "id" })

    @Test
    fun bornChildNeedsName() = runTest {
        assertNull(useCase(null, " ", 100, null, null))
        assertEquals("Mia", useCase(null, " Mia ", 100, null, null)?.name)
    }

    @Test
    fun unbornChildNeedsDueDateButNoName() = runTest {
        assertNull(useCase(null, "Mia", null, null, null))
        val child = assertNotNull(useCase(null, "", null, 200, null))
        assertEquals(200L, child.dueDateEpochDay)
        assertEquals(false, child.isBorn)
    }
}
