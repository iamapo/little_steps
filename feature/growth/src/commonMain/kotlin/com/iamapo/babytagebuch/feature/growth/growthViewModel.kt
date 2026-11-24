package com.iamapo.babytagebuch.feature.growth

import com.iamapo.babytagebuch.core.domain.model.Entry
import com.iamapo.babytagebuch.core.domain.model.EntryType
import com.iamapo.babytagebuch.core.domain.repository.EntryRepository
import com.iamapo.babytagebuch.core.presentation.BaseViewModel
import kotlinx.coroutines.launch

data class GrowthPoint(
    val occurredAt: Long,
    /** Grams or millimetres, unconverted – the platform formats units. */
    val value: Int,
)

data class GrowthUiState(
    val weights: List<GrowthPoint> = emptyList(),
    val heights: List<GrowthPoint> = emptyList(),
    val headCircumferences: List<GrowthPoint> = emptyList(),
    /** Newest first. */
    val measurements: List<Entry> = emptyList(),
)

class GrowthViewModel(
    childId: String,
    entryRepository: EntryRepository,
) : BaseViewModel<GrowthUiState>(GrowthUiState()) {
    init {
        scope.launch {
            entryRepository.observeEntries(childId).collect { entries ->
                val measurements = entries.filter { it.type == EntryType.MEASUREMENT }
                val chronological = measurements.sortedBy { it.occurredAt }
                fun series(value: (Entry) -> Int?) = chronological.mapNotNull { entry ->
                    value(entry)?.let { GrowthPoint(entry.occurredAt, it) }
                }
                setState {
                    GrowthUiState(
                        weights = series { it.weightGrams },
                        heights = series { it.heightMm },
                        headCircumferences = series { it.headCircumferenceMm },
                        measurements = measurements,
                    )
                }
            }
        }
    }
}
