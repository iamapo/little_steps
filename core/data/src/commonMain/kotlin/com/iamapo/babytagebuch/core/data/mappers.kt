package com.iamapo.babytagebuch.core.data

import com.iamapo.babytagebuch.core.data.db.ChildEntity
import com.iamapo.babytagebuch.core.data.db.EntryEntity
import com.iamapo.babytagebuch.core.data.db.PhotoEntity
import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.model.Photo

internal fun ChildEntity.toDomain() = Child(
    id = id,
    name = name,
    birthDateEpochDay = birthDateEpochDay,
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    dueDateEpochDay = dueDateEpochDay,
)

internal fun Child.toEntity(isDirty: Boolean) = ChildEntity(
    id = id,
    name = name,
    birthDateEpochDay = birthDateEpochDay,
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    isDirty = isDirty.toLong(),
    dueDateEpochDay = dueDateEpochDay,
)

internal fun EntryEntity.toDomain(photos: List<Photo> = emptyList()) = Entry(
    id = id,
    childId = childId,
    type = EntryType.entries.firstOrNull { it.name == type } ?: EntryType.MILESTONE,
    occurredAt = occurredAt,
    title = title,
    note = note,
    isMonthlyPhoto = isMonthlyPhoto != 0L,
    weightGrams = weightGrams?.toInt(),
    heightMm = heightMm?.toInt(),
    headCircumferenceMm = headCircumferenceMm?.toInt(),
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    photos = photos,
    drawing = drawing,
)

internal fun Entry.toEntity(isDirty: Boolean) = EntryEntity(
    id = id,
    childId = childId,
    type = type.name,
    occurredAt = occurredAt,
    title = title,
    note = note,
    isMonthlyPhoto = isMonthlyPhoto.toLong(),
    weightGrams = weightGrams?.toLong(),
    heightMm = heightMm?.toLong(),
    headCircumferenceMm = headCircumferenceMm?.toLong(),
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    isDirty = isDirty.toLong(),
    drawing = drawing,
)

internal fun PhotoEntity.toDomain() = Photo(
    id = id,
    childId = childId,
    ownerId = ownerId,
    fileName = fileName,
    sortIndex = sortIndex.toInt(),
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    latitude = latitude,
    longitude = longitude,
)

internal fun Photo.toEntity(isDirty: Boolean) = PhotoEntity(
    id = id,
    childId = childId,
    ownerId = ownerId,
    fileName = fileName,
    sortIndex = sortIndex.toLong(),
    updatedAt = updatedAt,
    deletedAt = deletedAt,
    isDirty = isDirty.toLong(),
    latitude = latitude,
    longitude = longitude,
)

private fun Boolean.toLong() = if (this) 1L else 0L
