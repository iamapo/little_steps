import MapKit
import PhotosUI
import Shared
import SwiftUI

struct EntryEditorView: View {
    let request: EditorRequest
    let overlayFileName: String?
    /// Before birth the monthly-photo flag marks bump photos.
    let isPregnant: Bool
    @State private var holder: ViewModelHolder<EntryEditorViewModel, EntryEditorUiState>
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isCameraPresented = false
    @State private var isHandwritingPresented = false
    @FocusState private var isNoteFocused: Bool
    @State private var didApplyRequest = false
    /// Earliest capture time of the photos picked from the library, offered as entry date.
    @State private var suggestedDate: Date?
    @Environment(\.dismiss) private var dismiss

    init(
        environment: AppEnvironment,
        childId: String,
        request: EditorRequest,
        overlayFileName: String?,
        isPregnant: Bool = false
    ) {
        self.request = request
        self.overlayFileName = overlayFileName
        self.isPregnant = isPregnant
        _holder = State(initialValue: ViewModelHolder(environment.container.entryEditorViewModel(
            childId: childId,
            entryId: request.entryId,
            type: request.type
        )))
    }

    var body: some View {
        let state = holder.state
        let entry = state.entry
        let viewModel = holder.viewModel
        NavigationStack {
            Form {
                if entry.type != .measurement && entry.type != .note {
                    photoSection(entry: entry)
                }

                Section {
                    TextField(
                        entry.type == .milestone ? "Was hast du entdeckt?" : "Titel (optional)",
                        text: Binding(get: { entry.title }, set: { viewModel.setTitle(title: $0) })
                    )
                    DatePicker(
                        "Zeitpunkt",
                        selection: Binding(
                            get: { Date(epochMillis: entry.occurredAt) },
                            set: { viewModel.setOccurredAt(millis: $0.epochMillis) }
                        ),
                        in: ...Date()
                    )
                    if let suggestedDate, suggestedDate.epochMillis / 60_000 != entry.occurredAt / 60_000 {
                        Button {
                            viewModel.setOccurredAt(millis: suggestedDate.epochMillis)
                        } label: {
                            Label(
                                "Aufnahmezeit übernehmen: \(suggestedDate.formatted(date: .abbreviated, time: .shortened))",
                                systemImage: "clock.arrow.circlepath"
                            )
                        }
                    }
                    if entry.type == .photo {
                        Toggle(isPregnant ? "Bauchfoto" : "Monatsfoto", isOn: Binding(get: { entry.isMonthlyPhoto }, set: { viewModel.setMonthlyPhoto(isMonthlyPhoto: $0) }))
                    }
                }

                if entry.type == .measurement {
                    Section("Messwerte") {
                        MeasurementField(title: "Gewicht", unit: "kg", factor: 1000, value: entry.weightGrams) {
                            viewModel.setWeightGrams(grams: $0)
                        }
                        MeasurementField(title: "Größe", unit: "cm", factor: 10, value: entry.heightMm) {
                            viewModel.setHeightMm(millimetres: $0)
                        }
                        MeasurementField(title: "Kopfumfang", unit: "cm", factor: 10, value: entry.headCircumferenceMm) {
                            viewModel.setHeadCircumferenceMm(millimetres: $0)
                        }
                    }
                }

                handwritingSection(entry: entry)

                Section {
                    TextField(
                        entry.type == .note ? "Was möchtest du festhalten?" : "Notiz",
                        text: Binding(get: { entry.note }, set: { viewModel.setNote(note: $0) }),
                        axis: .vertical
                    )
                    .lineLimit(entry.type == .note ? 6...20 : 3...10)
                    .focused($isNoteFocused)
                } footer: {
                    if let message = Self.message(for: state.validation) {
                        Text(message)
                            .foregroundStyle(.red)
                    }
                }
            }
            .appBackground()
            .navigationTitle(title(for: entry, isNew: state.isNew))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        PhotoStore.shared.delete(viewModel.unusedFileNames())
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { viewModel.save() }
                        .disabled(state.isLoading)
                }
            }
            .interactiveDismissDisabled()
            .onChange(of: state.isSaved) { _, isSaved in
                if isSaved {
                    PhotoStore.shared.delete(viewModel.unusedFileNames())
                    dismiss()
                }
            }
            .onChange(of: pickerItems) { _, items in
                Task { await importPickerItems(items) }
            }
            .fullScreenCover(isPresented: $isHandwritingPresented) {
                HandwritingCanvasView(initialBase64: entry.drawing) { viewModel.setDrawing(drawing: $0) }
            }
            .fullScreenCover(isPresented: $isCameraPresented) {
                OverlayCameraView(overlayFileName: entry.isMonthlyPhoto ? overlayFileName : nil) { fileName in
                    isCameraPresented = false
                    if let fileName {
                        addCameraPhoto(fileName)
                    }
                }
            }
            .task {
                guard !didApplyRequest else { return }
                didApplyRequest = true
                if let fileName = request.initialFileName {
                    addCameraPhoto(fileName)
                }
                if request.isMonthlyPhoto {
                    viewModel.setMonthlyPhoto(isMonthlyPhoto: true)
                }
                if let title = request.initialTitle {
                    viewModel.setTitle(title: title)
                }
                // A new note starts where it is written: the canvas on the iPad, the text field on the iPhone.
                if request.type == .note && request.entryId == nil {
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        isHandwritingPresented = true
                    } else {
                        isNoteFocused = true
                    }
                }
            }
        }
    }

    private func photoSection(entry: Entry) -> some View {
        Section {
            if !entry.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(entry.photos) { photo in
                            PhotoThumbnail(fileName: photo.fileName, maxPixelSize: 400)
                                .frame(width: 110, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        holder.viewModel.removePhoto(photoId: photo.id)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.title3)
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .padding(4)
                                    .accessibilityLabel("Foto entfernen")
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            if let coordinate = entry.coordinate {
                NavigationLink {
                    Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 2000, longitudinalMeters: 2000))) {
                        Marker(PlaceNames.shared.name(for: coordinate) ?? "", coordinate: coordinate)
                    }
                    .tint(.accentColor)
                    .navigationTitle(PlaceNames.shared.name(for: coordinate) ?? String(localized: "Aufnahmeort"))
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 3000, longitudinalMeters: 3000)), interactionModes: []) {
                            Annotation("", coordinate: coordinate) {
                                Circle()
                                    .fill(Color.accentColor)
                                    .stroke(.white, lineWidth: 3)
                                    .frame(width: 16, height: 16)
                            }
                        }
                        .mapStyle(.standard(pointsOfInterest: .excludingAll))
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .allowsHitTesting(false)
                        Label(PlaceNames.shared.name(for: coordinate) ?? String(localized: "Aufnahmeort"), systemImage: "mappin.and.ellipse")
                    }
                    .padding(.vertical, 4)
                }
                .task {
                    await PlaceNames.shared.resolve([coordinate])
                }
            }
            // The shared library gives item identifiers, needed to read the capture location.
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images, photoLibrary: .shared()) {
                Label("Aus Mediathek wählen", systemImage: "photo.on.rectangle")
            }
            Button {
                isCameraPresented = true
            } label: {
                Label("Foto aufnehmen", systemImage: "camera")
            }
        } header: {
            Text("Fotos")
        }
    }

    /// Created and edited on the iPad only; the iPhone just shows an existing note.
    @ViewBuilder
    private func handwritingSection(entry: Entry) -> some View {
        let canEdit = UIDevice.current.userInterfaceIdiom == .pad
        if canEdit || entry.drawing != nil {
            Section("Handschrift") {
                if let drawing = entry.drawing {
                    HandwrittenNoteImage(base64: drawing)
                        .frame(maxWidth: .infinity, maxHeight: 220)
                        .padding(.vertical, 4)
                }
                if canEdit {
                    Button {
                        isHandwritingPresented = true
                    } label: {
                        Label(
                            entry.drawing == nil ? "Handschriftliche Notiz" : "Handschrift bearbeiten",
                            systemImage: "pencil.tip"
                        )
                    }
                    if entry.drawing != nil {
                        Button("Handschrift entfernen", systemImage: "trash", role: .destructive) {
                            holder.viewModel.setDrawing(drawing: nil)
                        }
                    }
                }
            }
        }
    }

    private func importPickerItems(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        let canReadLocation = await PhotoStore.requestLibraryAccess()
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let fileName = try? PhotoStore.shared.save(data: data) {
                // The file's own GPS data covers photos the picker passes on with location.
                let libraryCoordinate = canReadLocation ? PhotoStore.libraryLocation(of: item.itemIdentifier)?.coordinate : nil
                let coordinate = libraryCoordinate ?? PhotoStore.location(of: data)
                holder.viewModel.addPhoto(
                    fileName: fileName,
                    latitude: KotlinDouble.from(coordinate?.latitude),
                    longitude: KotlinDouble.from(coordinate?.longitude)
                )
                // Future dates would fall outside the DatePicker range.
                if let captureDate = PhotoStore.captureDate(of: data), captureDate <= Date() {
                    suggestedDate = min(suggestedDate ?? captureDate, captureDate)
                }
            }
        }
        pickerItems = []
    }

    /// Camera photos carry their location in the file's GPS metadata.
    private func addCameraPhoto(_ fileName: String) {
        let data = try? Data(contentsOf: PhotoStore.shared.url(for: fileName))
        let coordinate = data.flatMap { PhotoStore.location(of: $0) }
        holder.viewModel.addPhoto(
            fileName: fileName,
            latitude: KotlinDouble.from(coordinate?.latitude),
            longitude: KotlinDouble.from(coordinate?.longitude)
        )
    }

    private func title(for entry: Entry, isNew: Bool) -> String {
        switch entry.type {
        case .measurement: return isNew ? String(localized: "Neue Messung") : String(localized: "Messung")
        case .milestone: return isNew ? String(localized: "Neue Entdeckung") : String(localized: "Entdeckung")
        case .note: return isNew ? String(localized: "Neue Notiz") : String(localized: "Notiz")
        default: return isNew ? String(localized: "Neues Foto") : String(localized: "Foto")
        }
    }

    static func message(for validation: EntryValidation) -> String? {
        switch validation {
        case .missingPhoto: return String(localized: "Bitte füge mindestens ein Foto hinzu.")
        case .missingTitle: return String(localized: "Bitte beschreibe kurz, was passiert ist.")
        case .missingMeasurement: return String(localized: "Bitte gib mindestens einen Messwert ein.")
        case .missingNote: return String(localized: "Bitte schreib etwas auf.")
        case .invalidMeasurement: return String(localized: "Messwerte müssen größer als 0 sein.")
        default: return nil
        }
    }
}

/// Decimal input in kg/cm stored as integer grams/millimetres.
private struct MeasurementField: View {
    let title: LocalizedStringKey
    let unit: String
    let factor: Double
    let value: KotlinInt?
    let onChange: (KotlinInt?) -> Void

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(
                    "–",
                    value: Binding<Double?>(
                        get: { value.map { Double($0.int32Value) / factor } },
                        set: { onChange(KotlinInt.from($0.map { Int(($0 * factor).rounded()) })) }
                    ),
                    format: .number.precision(.fractionLength(0...3))
                )
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                Text(unit)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
