package com.iamapo.babytagebuch.core.presentation

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/** Handle returned to Swift; call [close] when the observing view goes away. */
fun interface Closeable {
    fun close()
}

/**
 * MVVM base: one immutable UI state exposed as [state].
 * [observe] bridges the StateFlow to Swift callbacks (replaces SKIE, which does not support Kotlin 2.4).
 */
abstract class BaseViewModel<S : Any>(initialState: S) {
    protected val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val mutableState = MutableStateFlow(initialState)

    val state: StateFlow<S> = mutableState.asStateFlow()

    val currentState: S get() = mutableState.value

    protected fun setState(reducer: S.() -> S) {
        mutableState.update(reducer)
    }

    /** Calls [onChange] on the main thread with the current and every following state. */
    fun observe(onChange: (S) -> Unit): Closeable {
        val job = scope.launch { state.collect { onChange(it) } }
        return Closeable { job.cancel() }
    }

    /** Ends all work of this ViewModel. */
    open fun clear() {
        scope.cancel()
    }
}
