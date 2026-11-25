import CloudKit
import PhotosUI
import Shared
import SwiftUI

/// Onboarding (existing == nil) and editing of the child's name, birth date and profile photo.
struct ChildEditorView: View {
    let environment: AppEnvironment
    let existing: Child?
    var profilePhoto: Photo?
    /// "Baby ist da": opens with "born" switched on.
    var marksBirth = false
    var onSaved: (() -> Void)?
    @State private var holder: ViewModelHolder<ChildEditorViewModel, ChildEditorUiState>
    @State private var pickerItem: PhotosPickerItem?
    @State private var accountStatus: CKAccountStatus?
    @Environment(\.dismiss) private var dismiss

    init(
        environment: AppEnvironment,
        existing: Child?,
        profilePhoto: Photo? = nil,
        marksBirth: Bool = false,
        onSaved: (() -> Void)? = nil
    ) {
        self.environment = environment
        self.existing = existing
        self.profilePhoto = profilePhoto
        self.marksBirth = marksBirth
        self.onSaved = onSaved
        _holder = State(initialValue: ViewModelHolder(
            environment.container.childEditorViewModel(existing: existing, todayEpochDay: Date().epochDay)
        ))
    }

    private var isOnboarding: Bool { existing == nil }

    var body: some View {
        let state = holder.state
        let viewModel = holder.viewModel
        Form {
            if isOnboarding {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.tint)
                        Text("Willkommen bei Little Steps")
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                        Text("Halte Fotos, Messungen und erste Entdeckungen fest – auf Wunsch schon ab dem positiven Test.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)
            }

            Section {
                HStack {
                    Spacer()
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        profileImage(state: state)
                            .frame(width: 96, height: 96)
                            .clipShape(Circle())
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.circle.fill")
                                    .font(.title2)
                                    .symbolRenderingMode(.multicolor)
                                    .background(Circle().fill(.background))
                            }
                    }
                    .accessibilityLabel("Profilfoto wählen")
                    Spacer()
                }
            }
            .listRowBackground(Color.clear)

            Section {
                TextField(state.isBorn ? "Name" : "Name (optional)", text: Binding(get: { state.name }, set: { viewModel.setName(name: $0) }))
                    .textContentType(.givenName)
                Toggle("Schon geboren", isOn: Binding(get: { state.isBorn }, set: { viewModel.setBorn(isBorn: $0) }))
                if state.isBorn {
                    DatePicker(
                        "Geburtstag",
                        selection: Binding(
                            get: { Date(epochDay: state.birthDateEpochDay) },
                            set: { viewModel.setBirthDateEpochDay(epochDay: $0.epochDay) }
                        ),
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    Toggle("Errechneter Termin bekannt", isOn: Binding(
                        get: { state.dueDateEpochDay != nil },
                        set: { viewModel.setDueDateEpochDay(epochDay: $0 ? KotlinLong(longLong: state.birthDateEpochDay) : nil) }
                    ))
                }
                if let dueDateEpochDay = state.dueDateEpochDay {
                    DatePicker(
                        "Errechneter Termin",
                        selection: Binding(
                            get: { Date(epochDay: dueDateEpochDay.int64Value) },
                            set: { viewModel.setDueDateEpochDay(epochDay: KotlinLong(longLong: $0.epochDay)) }
                        ),
                        displayedComponents: .date
                    )
                }
            } footer: {
                Text("Mit dem errechneten Termin zeigt das Tagebuch bei Einträgen vor der Geburt die Schwangerschaftswoche.")
            }

            if isOnboarding {
                Section {
                    if accountStatus != nil, accountStatus != .available {
                        Label("iCloud ist nicht verfügbar. Das Tagebuch wird nur auf diesem Gerät gespeichert, bis du dich in iCloud anmeldest.", systemImage: "icloud.slash")
                            .foregroundStyle(.secondary)
                    }
                    Label("Wurdest du eingeladen? Öffne einfach den Link aus der Einladung, dann erscheint das gemeinsame Tagebuch hier.", systemImage: "person.2")
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)
            }
        }
        .appBackground()
        .navigationTitle(isOnboarding ? "Dein Baby" : marksBirth ? "Baby ist da!" : "Kind bearbeiten")
        .navigationBarTitleDisplayMode(isOnboarding ? .large : .inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(isOnboarding ? "Los geht's" : "Sichern") {
                    viewModel.save()
                }
                .disabled(!state.canSave)
            }
        }
        .onChange(of: pickerItem) { _, item in
            Task { await loadPhoto(item) }
        }
        .onChange(of: state.isSaved) { _, isSaved in
            if isSaved, !isOnboarding {
                onSaved?()
                dismiss()
            }
        }
        .task {
            if marksBirth, !state.isBorn {
                viewModel.setBorn(isBorn: true)
            }
            if isOnboarding {
                accountStatus = await environment.cloudSync.accountStatus()
            }
        }
    }

    @ViewBuilder
    private func profileImage(state: ChildEditorUiState) -> some View {
        if let fileName = state.newProfilePhotoFileName ?? profilePhoto?.fileName {
            PhotoThumbnail(fileName: fileName, maxPixelSize: 300)
        } else {
            Circle()
                .fill(.quaternary)
                .overlay {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.secondary)
                }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let fileName = try? PhotoStore.shared.save(data: data)
        else {
            return
        }
        holder.viewModel.setProfilePhoto(fileName: fileName)
    }
}
