import Charts
import Shared
import SwiftUI

struct GrowthView: View {
    let environment: AppEnvironment
    let child: Child
    @State private var holder: ViewModelHolder<GrowthViewModel, GrowthUiState>
    @State private var metric = Metric.weight
    @State private var editorRequest: EditorRequest?

    enum Metric: String, CaseIterable, Identifiable {
        case weight, height, head
        var id: Self { self }

        var title: LocalizedStringKey {
            switch self {
            case .weight: "Gewicht"
            case .height: "Größe"
            case .head: "Kopfumfang"
            }
        }
    }

    init(environment: AppEnvironment, child: Child) {
        self.environment = environment
        self.child = child
        _holder = State(initialValue: ViewModelHolder(environment.container.growthViewModel(childId: child.id)))
    }

    var body: some View {
        let state = holder.state
        NavigationStack {
            List {
                Section {
                    Picker("Messwert", selection: $metric) {
                        ForEach(Metric.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                    let metricPoints = points(for: metric, in: state)
                    VStack(alignment: .leading, spacing: 12) {
                        if let latest = metricPoints.last {
                            Text(formatted(latest.value))
                                .font(.largeTitle)
                        }
                        chart(points: metricPoints)
                            .frame(height: 240)
                    }
                    .padding(.vertical, 8)
                    .listRowBackground(Color.cardBackground)
                }

                Section {
                    ForEach(state.measurements) { entry in
                        Button {
                            editorRequest = EditorRequest(type: .measurement, entryId: entry.id)
                        } label: {
                            EntryRowView(entry: entry)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.cardBackground)
                    }
                } header: {
                    Text("Messungen")
                        .sectionTitleStyle()
                }
            }
            .listRowSpacing(12)
            .appBackground()
            .overlay {
                if state.measurements.isEmpty {
                    ContentUnavailableView {
                        Label("Noch keine Messungen", systemImage: "ruler")
                    } description: {
                        Text("Trage Gewicht, Größe oder Kopfumfang ein, um die Entwicklung zu sehen.")
                    } actions: {
                        Button("Messung eintragen") { editorRequest = EditorRequest(type: .measurement) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Wachstum")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Messung eintragen", systemImage: "plus") {
                        editorRequest = EditorRequest(type: .measurement)
                    }
                }
            }
            .sheet(item: $editorRequest) { request in
                EntryEditorView(environment: environment, childId: child.id, request: request, overlayFileName: nil)
            }
        }
    }

    private func points(for metric: Metric, in state: GrowthUiState) -> [GrowthPoint] {
        switch metric {
        case .weight: state.weights
        case .height: state.heights
        case .head: state.headCircumferences
        }
    }

    private func formatted(_ value: Int32) -> String {
        metric == .weight ? Formatting.weight(grams: value) : Formatting.length(millimetres: value)
    }

    private func chart(points: [GrowthPoint]) -> some View {
        let isWeight = metric == .weight
        return Chart(points, id: \.occurredAt) { point in
            let date = Date(epochMillis: point.occurredAt)
            let value = isWeight ? Double(point.value) / 1000 : Double(point.value) / 10
            LineMark(x: .value("Datum", date), y: .value("Wert", value))
                .interpolationMethod(.catmullRom)
            PointMark(x: .value("Datum", date), y: .value("Wert", value))
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(isWeight ? "kg" : "cm")
        .overlay {
            if points.isEmpty {
                Text("Keine Werte")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
