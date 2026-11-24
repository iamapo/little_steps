package com.iamapo.babytagebuch.core.domain.repository

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Photo
import kotlinx.coroutines.flow.Flow

interface ChildRepository {
    /** Active (not deleted) children, oldest first. */
    fun observeChildren(): Flow<List<Child>>

    fun observeProfilePhoto(childId: String): Flow<Photo?>

    suspend fun save(child: Child)

    suspend fun saveProfilePhoto(photo: Photo)
}
