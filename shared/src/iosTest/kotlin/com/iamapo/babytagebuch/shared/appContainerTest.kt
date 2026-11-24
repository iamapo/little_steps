package com.iamapo.babytagebuch.shared

import com.iamapo.babytagebuch.core.domain.model.EntryType
import kotlin.test.Test
import kotlin.test.assertTrue

class AppContainerTest {
    @Test
    fun resolvesViewModelsWithNullableParameters() {
        val container = AppContainer()
        assertTrue(container.entryEditorViewModel("c", null, EntryType.PHOTO).currentState.isNew)
        assertTrue(container.childEditorViewModel(null, 0).currentState.name.isEmpty())
    }
}
