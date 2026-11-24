package com.iamapo.babytagebuch.shared

import app.cash.sqldelight.db.SqlDriver
import com.iamapo.babytagebuch.core.data.DataRepositories
import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.repository.CloudSyncGateway
import com.iamapo.babytagebuch.core.domain.usecase.BuildMemoryBookUseCase
import com.iamapo.babytagebuch.core.domain.usecase.DeleteEntryUseCase
import com.iamapo.babytagebuch.core.domain.usecase.MergeBackupUseCase
import com.iamapo.babytagebuch.core.domain.usecase.PurgeDeletedEntriesUseCase
import com.iamapo.babytagebuch.core.domain.usecase.ReminderScheduleUseCase
import com.iamapo.babytagebuch.core.domain.usecase.SaveChildUseCase
import com.iamapo.babytagebuch.core.domain.usecase.SaveEntryUseCase
import com.iamapo.babytagebuch.core.domain.util.IdGenerator
import com.iamapo.babytagebuch.core.domain.util.NowProvider
import com.iamapo.babytagebuch.core.domain.util.SystemNowProvider
import com.iamapo.babytagebuch.core.domain.util.UuidIdGenerator
import com.iamapo.babytagebuch.feature.backup.BackupViewModel
import com.iamapo.babytagebuch.feature.diary.AppViewModel
import com.iamapo.babytagebuch.feature.diary.DeletedEntriesViewModel
import com.iamapo.babytagebuch.feature.diary.DiaryViewModel
import com.iamapo.babytagebuch.feature.diary.EntryEditorViewModel
import com.iamapo.babytagebuch.feature.growth.GrowthViewModel
import com.iamapo.babytagebuch.feature.settings.ChildEditorViewModel
import com.iamapo.babytagebuch.feature.settings.SettingsViewModel
import org.koin.dsl.module

internal fun appModule(driver: SqlDriver) = module {
    single { DataRepositories(driver) }
    single { get<DataRepositories>().childRepository }
    single { get<DataRepositories>().entryRepository }
    single { get<DataRepositories>().syncRepository }
    single { get<DataRepositories>().backupRepository }
    single { get<DataRepositories>().settingsRepository }
    single { DelegatingCloudSyncGateway() }
    single<CloudSyncGateway> { get<DelegatingCloudSyncGateway>() }
    single<NowProvider> { SystemNowProvider }
    single<IdGenerator> { UuidIdGenerator }

    factory { SaveEntryUseCase(get(), get(), get()) }
    factory { DeleteEntryUseCase(get(), get(), get()) }
    factory { PurgeDeletedEntriesUseCase(get(), get(), get()) }
    factory { SaveChildUseCase(get(), get(), get(), get()) }
    factory { ReminderScheduleUseCase() }
    factory { BuildMemoryBookUseCase() }
    factory { MergeBackupUseCase(get(), get()) }

    factory { AppViewModel(get(), get(), get()) }
    factory { (childId: String) -> DiaryViewModel(childId, get(), get(), get()) }
    factory { (childId: String, entryId: String?, type: EntryType) ->
        EntryEditorViewModel(childId, entryId, type, get(), get(), get(), get())
    }
    factory { (childId: String) -> DeletedEntriesViewModel(childId, get(), get()) }
    factory { (childId: String) -> GrowthViewModel(childId, get()) }
    factory { (existing: Child?, todayEpochDay: Long) -> ChildEditorViewModel(existing, todayEpochDay, get()) }
    factory { (childId: String, todayEpochDay: Long) -> SettingsViewModel(childId, todayEpochDay, get(), get(), get()) }
    factory { (child: Child, todayEpochDay: Long) ->
        BackupViewModel(child, todayEpochDay, get(), get(), get(), get())
    }
}
