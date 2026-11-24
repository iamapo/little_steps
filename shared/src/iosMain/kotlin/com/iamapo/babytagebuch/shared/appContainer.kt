package com.iamapo.babytagebuch.shared

import com.iamapo.babytagebuch.core.data.createDatabaseDriver
import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.repository.SyncRepository
import com.iamapo.babytagebuch.feature.backup.BackupViewModel
import com.iamapo.babytagebuch.feature.diary.AppViewModel
import com.iamapo.babytagebuch.feature.diary.DeletedEntriesViewModel
import com.iamapo.babytagebuch.feature.diary.DiaryViewModel
import com.iamapo.babytagebuch.feature.diary.EntryEditorViewModel
import com.iamapo.babytagebuch.feature.growth.GrowthViewModel
import com.iamapo.babytagebuch.feature.settings.ChildEditorViewModel
import com.iamapo.babytagebuch.feature.settings.SettingsViewModel
import org.koin.core.Koin
import org.koin.core.parameter.parametersOf
import org.koin.dsl.koinApplication

/** Composition root for Swift. Create exactly one instance at app start. */
class AppContainer {
    private val koin: Koin = koinApplication { modules(appModule(createDatabaseDriver())) }.koin

    val syncRepository: SyncRepository get() = koin.get()

    /** Registers the platform sync engine; until then local changes are only stored. */
    fun setCloudSyncGateway(gateway: CloudSyncGateway) {
        koin.get<DelegatingCloudSyncGateway>().delegate = gateway
    }

    fun appViewModel(): AppViewModel = koin.get()

    fun diaryViewModel(childId: String): DiaryViewModel = koin.get { parametersOf(childId) }

    /** [entryId] null creates a new entry of [type]. */
    fun entryEditorViewModel(
        childId: String,
        entryId: String?,
        type: EntryType,
    ): EntryEditorViewModel = koin.get { parametersOf(childId, entryId, type) }

    fun deletedEntriesViewModel(childId: String): DeletedEntriesViewModel = koin.get { parametersOf(childId) }

    fun growthViewModel(childId: String): GrowthViewModel = koin.get { parametersOf(childId) }

    fun childEditorViewModel(
        existing: Child?,
        todayEpochDay: Long,
    ): ChildEditorViewModel = koin.get { parametersOf(existing, todayEpochDay) }

    fun settingsViewModel(
        childId: String,
        todayEpochDay: Long,
    ): SettingsViewModel = koin.get { parametersOf(childId, todayEpochDay) }

    fun backupViewModel(
        child: Child,
        todayEpochDay: Long,
    ): BackupViewModel = koin.get { parametersOf(child, todayEpochDay) }
}
