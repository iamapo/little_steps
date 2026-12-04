import Shared
import SwiftUI

/// What the editor sheet should open with.
struct EditorRequest: Identifiable {
    let id = UUID()
    let type: EntryType
    var entryId: String?
    var initialFileName: String?
    var isMonthlyPhoto = false
    var initialTitle: String?
}

struct DiaryView: View {
    let environment: AppEnvironment
    let holder: ViewModelHolder<DiaryViewModel, DiaryUiState>
    let children: [Child]
    let onSelectChild: (String) -> Void
    @State private var editorRequest: EditorRequest?
    @State private var isCameraPresented = false
    @State private var isBirthPresented = false
    @State private var didMarkBirth = false
    @State private var authors: DiaryAuthors?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let state = holder.state
        let isPregnant = state.child?.isBorn == false
        // Before birth the overlay camera shows the last bump photo instead of the last monthly photo.
        let overlayFileName = (isPregnant ? state.lastBumpPhoto : state.lastMonthlyPhoto)?.fileName
        NavigationStack {
            Group {
                // iPad and other wide windows: month timeline with entry cards.
                if sizeClass == .regular {
                    DiaryTimelineView(
                        sections: state.sections,
                        child: state.child,
                        authors: authors,
                        onOpen: { editorRequest = EditorRequest(type: $0.type, entryId: $0.id) },
                        onDelete: { holder.viewModel.delete(entryId: $0.id) }
                    ) {
                        if let child = state.child {
                            DiaryHeaderView(child: child, profilePhoto: state.profilePhoto) {
                                isBirthPresented = true
                            }
                        }
                    }
                } else {
                    entryList(state: state)
                }
            }
            .appBackground()
            .overlay {
                if state.isEmpty {
                    ContentUnavailableView {
                        Label("Noch keine Einträge", systemImage: "book")
                    } description: {
                        Text("Halte das erste Foto, eine Messung oder eine neue Entdeckung fest.")
                    } actions: {
                        Button("Ersten Eintrag anlegen") {
                            editorRequest = EditorRequest(type: .photo)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle(state.child?.displayName ?? "")
            // Reload on return to foreground: the partner may have accepted the share since launch.
            .task(id: [state.child?.id, "\(scenePhase)"]) {
                if authors != nil, scenePhase != .active {
                    return
                }
                if let child = state.child {
                    authors = await environment.cloudSync.authors(for: child)
                }
            }
            .toolbar {
                if children.count > 1 {
                    ToolbarItem(placement: .topBarLeading) {
                        Menu {
                            ForEach(children, id: \.id) { child in
                                Button(child.displayName) { onSelectChild(child.id) }
                            }
                        } label: {
                            Label("Kind wechseln", systemImage: "person.2")
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    AddEntryMenu(
                        isPregnant: isPregnant,
                        onSelect: { editorRequest = EditorRequest(type: $0) },
                        onTemplate: { editorRequest = EditorRequest(type: $0.type, initialTitle: $0.title) },
                        onMonthlyPhoto: { isCameraPresented = true }
                    )
                }
            }
            .sheet(item: $editorRequest) { request in
                EntryEditorView(
                    environment: environment,
                    childId: state.child?.id ?? "",
                    request: request,
                    overlayFileName: overlayFileName,
                    isPregnant: isPregnant
                )
            }
            .sheet(isPresented: $isBirthPresented, onDismiss: openBirthMeasurement) {
                if let child = state.child {
                    NavigationStack {
                        ChildEditorView(
                            environment: environment,
                            existing: child,
                            profilePhoto: state.profilePhoto,
                            marksBirth: true,
                            onSaved: { didMarkBirth = true }
                        )
                    }
                }
            }
            .fullScreenCover(isPresented: $isCameraPresented) {
                OverlayCameraView(overlayFileName: overlayFileName) { fileName in
                    isCameraPresented = false
                    if let fileName {
                        editorRequest = EditorRequest(type: .photo, initialFileName: fileName, isMonthlyPhoto: true)
                    }
                }
            }
        }
    }

    /// Phone layout: one list, newest month first.
    private func entryList(state: DiaryUiState) -> some View {
        List {
            if let child = state.child {
                DiaryHeaderView(child: child, profilePhoto: state.profilePhoto) {
                    isBirthPresented = true
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            ForEach(state.sections, id: \.lifeMonth) { section in
                Section {
                    ForEach(section.entries) { entry in
                        Button {
                            editorRequest = EditorRequest(type: entry.type, entryId: entry.id)
                        } label: {
                            EntryRowView(entry: entry, child: state.child, authors: authors)
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Löschen", systemImage: "trash", role: .destructive) {
                                holder.viewModel.delete(entryId: entry.id)
                            }
                        }
                        .contextMenu {
                            Button("Bearbeiten", systemImage: "pencil") {
                                editorRequest = EditorRequest(type: entry.type, entryId: entry.id)
                            }
                            Button("Löschen", systemImage: "trash", role: .destructive) {
                                holder.viewModel.delete(entryId: entry.id)
                            }
                        }
                        .listRowBackground(Color.cardBackground)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    }
                } header: {
                    Text(Formatting.section(lifeMonth: section.lifeMonth))
                        .sectionTitleStyle()
                }
            }
        }
        // Row spacing turns each entry into its own rounded card.
        .listRowSpacing(12)
    }

    /// After "Baby ist da" the birth weight and length are recorded right away.
    private func openBirthMeasurement() {
        guard didMarkBirth else { return }
        didMarkBirth = false
        editorRequest = EditorRequest(type: .measurement, initialTitle: String(localized: "Geburt"))
    }
}

/// Pre-filled entry for pregnancy events; built on the existing entry types.
struct EntryTemplate: Identifiable {
    let title: String
    let type: EntryType
    let symbol: String
    var id: String { title }

    static let pregnancyEvents = [
        EntryTemplate(title: String(localized: "Positiver Schwangerschaftstest"), type: .photo, symbol: "checkmark.seal"),
        EntryTemplate(title: String(localized: "Ultraschall"), type: .photo, symbol: "waveform.path.ecg"),
        EntryTemplate(title: String(localized: "Herzschlag gehört"), type: .milestone, symbol: "heart"),
        EntryTemplate(title: String(localized: "Geschlecht erfahren"), type: .milestone, symbol: "questionmark.circle"),
        EntryTemplate(title: String(localized: "Erste Tritte gespürt"), type: .milestone, symbol: "hand.wave"),
        EntryTemplate(title: String(localized: "Name gefunden"), type: .milestone, symbol: "character.cursor.ibeam"),
    ]

    // Milestones, so the scan/photo stays optional.
    static let documents = [
        EntryTemplate(title: String(localized: "Mutterpass"), type: .milestone, symbol: "book.closed"),
        EntryTemplate(title: String(localized: "Vaterschaftsanerkennung"), type: .milestone, symbol: "doc.text"),
        EntryTemplate(title: String(localized: "Sorgerechtserklärung"), type: .milestone, symbol: "doc.text"),
    ]
}

struct AddEntryMenu: View {
    let isPregnant: Bool
    let onSelect: (EntryType) -> Void
    let onTemplate: (EntryTemplate) -> Void
    let onMonthlyPhoto: () -> Void

    var body: some View {
        Menu {
            if isPregnant {
                Button("Bauchfoto aufnehmen", systemImage: "camera.viewfinder", action: onMonthlyPhoto)
            } else {
                Button("Monatsfoto aufnehmen", systemImage: "camera.viewfinder", action: onMonthlyPhoto)
            }
            Button("Foto", systemImage: "photo") { onSelect(.photo) }
            Button("Messung", systemImage: "ruler") { onSelect(.measurement) }
            Button("Entdeckung", systemImage: "sparkles") { onSelect(.milestone) }
            Button("Notiz", systemImage: "pencil.and.scribble") { onSelect(.note) }
            Menu("Schwangerschaft", systemImage: "figure.and.child.holdinghands") {
                templateButtons(EntryTemplate.pregnancyEvents)
                Menu("Dokumente", systemImage: "doc.text") {
                    templateButtons(EntryTemplate.documents)
                }
            }
        } label: {
            Label("Neuer Eintrag", systemImage: "plus")
        }
    }

    private func templateButtons(_ templates: [EntryTemplate]) -> some View {
        ForEach(templates) { template in
            Button(template.title, systemImage: template.symbol) { onTemplate(template) }
        }
    }
}

struct DiaryHeaderView: View {
    let child: Child
    let profilePhoto: Photo?
    let onBorn: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Group {
                if let profilePhoto {
                    PhotoThumbnail(fileName: profilePhoto.fileName, maxPixelSize: 200)
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable()
                        .foregroundStyle(.tint)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.cardBackground, lineWidth: 3))
            VStack(alignment: .leading, spacing: 2) {
                if let birthDay = child.birthDay {
                    Text(Formatting.age(birth: birthDay, at: Date()))
                        .font(.title3)
                    Text("geboren am \(birthDay.formatted(date: .long, time: .omitted))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(child.pregnancyWeek(at: Date()) ?? String(localized: "Schwangerschaft"))
                        .font(.headline)
                    if let dueDay = child.dueDay {
                        Text("ET \(dueDay.formatted(date: .long, time: .omitted))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if !child.isBorn {
                Button("Baby ist da!", action: onBorn)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 8)
        // Keep the "Baby ist da" button reachable on its own.
        .accessibilityElement(children: child.isBorn ? .combine : .contain)
    }
}
