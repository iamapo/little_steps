package com.iamapo.babytagebuch.core.domain.usecase

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Photo
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.util.IdGenerator
import com.iamapo.babytagebuch.core.domain.util.NowProvider

class SaveChildUseCase(
    private val childRepository: ChildRepository,
    private val cloudSyncGateway: CloudSyncGateway,
    private val nowProvider: NowProvider,
    private val idGenerator: IdGenerator,
) {
    /**
     * Creates the child if [existing] is null. A non-null [profilePhotoFileName] replaces the profile photo.
     * Pass [birthDateEpochDay] = null while pregnant; then the name may stay blank but a due date is required.
     * @return the saved child, or null if the data is incomplete.
     */
    suspend operator fun invoke(
        existing: Child?,
        name: String,
        birthDateEpochDay: Long?,
        dueDateEpochDay: Long?,
        profilePhotoFileName: String?,
    ): Child? {
        val isComplete = if (birthDateEpochDay == null) dueDateEpochDay != null else name.isNotBlank()
        if (!isComplete) {
            return null
        }
        val now = nowProvider.nowMillis()
        val child = Child(
            id = existing?.id ?: idGenerator.newId(),
            name = name.trim(),
            birthDateEpochDay = birthDateEpochDay,
            updatedAt = now,
            dueDateEpochDay = dueDateEpochDay,
        )
        childRepository.save(child)
        if (profilePhotoFileName != null) {
            childRepository.saveProfilePhoto(
                Photo(
                    id = idGenerator.newId(),
                    childId = child.id,
                    ownerId = child.id,
                    fileName = profilePhotoFileName,
                    sortIndex = 0,
                    updatedAt = now,
                ),
            )
        }
        cloudSyncGateway.localChangesAvailable()
        return child
    }
}
