import MapKit
import Shared
import SwiftUI

/// Entries grouped by the town their photos were taken in.
struct Place: Identifiable, Hashable {
    let id: String
    let name: String
    let coordinate: CLLocationCoordinate2D
    let entries: [Entry]

    static func == (lhs: Place, rhs: Place) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.entries == rhs.entries
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct PlacesView: View {
    let environment: AppEnvironment
    let holder: ViewModelHolder<DiaryViewModel, DiaryUiState>
    @State private var selectedPlace: Place?
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        let state = holder.state
        let entries = state.sections.flatMap(\.entries).filter { $0.coordinate != nil }
        let places = Self.places(from: entries)
        NavigationStack {
            List {
                Section {
                    Map(position: $position, selection: $selectedPlace) {
                        ForEach(places) { place in
                            Marker(place.name, systemImage: "photo", coordinate: place.coordinate)
                                .tag(place)
                        }
                    }
                    .tint(.accentColor)
                    .frame(height: 320)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    ForEach(places) { place in
                        NavigationLink(value: place) {
                            PlaceRowView(place: place)
                        }
                        .listRowBackground(Color.cardBackground)
                    }
                } header: {
                    Text("Orte")
                        .sectionTitleStyle()
                }
            }
            .listRowSpacing(8)
            .appBackground()
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("Noch keine Orte", systemImage: "map")
                    } description: {
                        Text("Fotos mit Aufnahmeort aus der Kamera oder Mediathek erscheinen hier auf der Karte.")
                    }
                }
            }
            .navigationTitle("Orte")
            .navigationDestination(item: $selectedPlace) { place in
                PlaceDetailView(environment: environment, place: place, child: state.child)
            }
            .navigationDestination(for: Place.self) { place in
                PlaceDetailView(environment: environment, place: place, child: state.child)
            }
            .task(id: entries.count) {
                await PlaceNames.shared.resolve(entries.compactMap(\.coordinate))
            }
        }
    }

    /// Groups by resolved town; coordinates still without a name form their own place per ~100 m spot.
    static func places(from entries: [Entry]) -> [Place] {
        let placeNames = PlaceNames.shared
        let entryGroupMap = Dictionary(grouping: entries) { entry -> String in
            guard let coordinate = entry.coordinate else { return "" }
            return placeNames.name(for: coordinate) ?? String(format: "%.3f,%.3f", coordinate.latitude, coordinate.longitude)
        }
        return entryGroupMap.map { key, groupEntries in
            let coordinates = groupEntries.compactMap(\.coordinate)
            let center = CLLocationCoordinate2D(
                latitude: coordinates.map(\.latitude).reduce(0, +) / Double(coordinates.count),
                longitude: coordinates.map(\.longitude).reduce(0, +) / Double(coordinates.count)
            )
            let name = coordinates.first.flatMap { placeNames.name(for: $0) } ?? String(localized: "Unbekannter Ort")
            return Place(id: key, name: name, coordinate: center, entries: groupEntries)
        }
        .sorted { ($0.entries.count, $1.name) > ($1.entries.count, $0.name) }
    }
}

private struct PlaceRowView: View {
    let place: Place

    var body: some View {
        HStack(spacing: 12) {
            if let fileName = place.entries.first?.photos.first?.fileName {
                PhotoThumbnail(fileName: fileName, maxPixelSize: 200)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                    .font(.headline)
                Text("^[\(place.entries.count) Eintrag](inflect: true)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PlaceDetailView: View {
    let environment: AppEnvironment
    let place: Place
    let child: Child?
    @State private var editorRequest: EditorRequest?

    var body: some View {
        List {
            ForEach(place.entries) { entry in
                Button {
                    editorRequest = EditorRequest(type: entry.type, entryId: entry.id)
                } label: {
                    EntryRowView(entry: entry, child: child)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.cardBackground)
            }
        }
        .listRowSpacing(12)
        .appBackground()
        .navigationTitle(place.name)
        .sheet(item: $editorRequest) { request in
            EntryEditorView(
                environment: environment,
                childId: child?.id ?? "",
                request: request,
                overlayFileName: nil,
                isPregnant: child?.isBorn == false
            )
        }
    }
}
