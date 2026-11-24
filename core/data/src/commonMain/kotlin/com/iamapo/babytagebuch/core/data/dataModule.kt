package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.db.SqlDriver
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import com.iamapo.babytagebuch.core.domain.repository.BackupRepository
import com.iamapo.babytagebuch.core.domain.repository.ChildRepository
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.repository.SettingsRepository
import com.iamapo.babytagebuch.core.domain.repository.SyncRepository
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.IO

/** All repositories backed by one database. Wired into Koin by the `shared` module. */
class DataRepositories(
    driver: SqlDriver,
    dispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    private val database = DiaryDatabase(driver)
    val childRepository: ChildRepository = SqlChildRepository(database, dispatcher)
    val entryRepository: EntryRepository = SqlEntryRepository(database, dispatcher)
    val syncRepository: SyncRepository = SqlSyncRepository(database, dispatcher)
    val backupRepository: BackupRepository = SqlBackupRepository(database, dispatcher)
    val settingsRepository: SettingsRepository = SqlSettingsRepository(database, dispatcher)
}
