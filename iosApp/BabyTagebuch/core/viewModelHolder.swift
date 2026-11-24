import Foundation
import Observation
import Shared

/// Owns a Kotlin ViewModel and mirrors its StateFlow into SwiftUI observation.
@MainActor
@Observable
final class ViewModelHolder<ViewModel: BaseViewModel<State>, State: AnyObject> {
    let viewModel: ViewModel
    private(set) var state: State
    @ObservationIgnored private var subscription: Closeable?

    init(_ viewModel: ViewModel) {
        self.viewModel = viewModel
        self.state = viewModel.currentState
        subscription = viewModel.observe { [weak self] newState in
            self?.state = newState
        }
    }

    deinit {
        // Both calls only cancel coroutines and are thread-safe.
        subscription?.close()
        viewModel.clear()
    }
}
