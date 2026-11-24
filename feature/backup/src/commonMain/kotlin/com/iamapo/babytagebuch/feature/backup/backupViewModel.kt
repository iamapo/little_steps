package com.iamapo.babytagebuch.feature.backup

import com.iamapo.babytagebuch.core.domain.model.Child
import com.iamapo.babytagebuch.core.domain.model.DiarySnapshot
import com.iamapo.babytagebuch.core.domain.model.MemoryBookPage
import com.iamapo.babytagebuch.core.domain.repository.BackupRepository
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.domain.usecase.BuildMemoryBookUseCase
import com.iamapo.babytagebuch.core.domain.usecase.MergeBackupUseCase
import com.iamapo.babytagebuch.core.domain.util.lifeMonthOrNull
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.flow.first
import kotlinx.datetime.LocalDate

data class BackupUiState(
    /** Last life month that can be chosen for the memory book (current month of life). */
    val currentLifeMonth: Int,
)

/** Export/import and memory-book data. File handling (ZIP, JSON, PDF) is done by the platform. */
class BackupViewModel(
    private val child: Child,
    todayEpochDay: Long,
    private val backupRepository: BackupRepository,
    private val entryRepository: EntryRepository,
    private val mergeBackup: MergeBackupUseCase,
    private val buildMemoryBook: BuildMemoryBookUseCase,
) : BaseViewModel<BackupUiState>(
    BackupUiState(currentLifeMonth = lifeMonthOrNull(child.birthDate, LocalDate.fromEpochDays(todayEpochDay)) ?: 0),
) {
    suspend fun snapshot(): DiarySnapshot = backupRepository.snapshot()

    /** @return number of imported records. */
    suspend fun importSnapshot(snapshot: DiarySnapshot): Int = mergeBackup(snapshot)

    /** Wipes the local database. The platform stops sync and deletes photo files around this call. */
    suspend fun deleteAllLocalData() = backupRepository.deleteAll()

    suspend fun memoryBook(
        fromLifeMonth: Int,
        toLifeMonth: Int,
    ): List<MemoryBookPage> =
        buildMemoryBook(child, entryRepository.observeEntries(child.id).first(), fromLifeMonth, toLifeMonth)
}
