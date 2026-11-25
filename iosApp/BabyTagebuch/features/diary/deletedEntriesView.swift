import Shared
import SwiftUI

struct DeletedEntriesView: View {
    @State private var holder: ViewModelHolder<DeletedEntriesViewModel, DeletedEntriesUiState>

    init(environment: AppEnvironment, childId: String) {
        _holder = State(initialValue: ViewModelHolder(environment.container.deletedEntriesViewModel(childId: childId)))
    }

    var body: some View {
        let state = holder.state
        List {
            Section {
                ForEach(state.entries) { entry in
                    EntryRowView(entry: entry)
                        .swipeActions(edge: .leading) {
                            Button("Wiederherstellen", systemImage: "arrow.uturn.backward") {
                                holder.viewModel.restore(entryId: entry.id)
                            }
                            .tint(.accentColor)
                        }
                        .contextMenu {
                            Button("Wiederherstellen", systemImage: "arrow.uturn.backward") {
                                holder.viewModel.restore(entryId: entry.id)
                            }
                        }
                }
            } footer: {
                if !state.entries.isEmpty {
                    Text("Einträge werden nach \(state.retentionDays) Tagen endgültig gelöscht. Zum Wiederherstellen nach rechts wischen.")
                }
            }
        }
        .overlay {
            if state.entries.isEmpty {
                ContentUnavailableView("Keine gelöschten Einträge", systemImage: "trash")
            }
        }
        .appBackground()
        .navigationTitle("Zuletzt gelöscht")
    }
}
