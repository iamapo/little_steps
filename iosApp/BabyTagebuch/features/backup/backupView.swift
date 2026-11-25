import Shared
import SwiftUI
import UniformTypeIdentifiers

/// What "Zurücksetzen" removes.
private enum ResetScope {
    /// Local data only; the next sync downloads everything again.
    case device
    /// Local data plus own iCloud diaries; shared diaries are left.
    case everything
}

struct BackupView: View {
    let environment: AppEnvironment
    let isAppLockEnabled: Bool
    @State private var pendingReset: ResetScope?
    @State private var holder: ViewModelHolder<BackupViewModel, BackupUiState>
    @State private var exportURL: URL?
    @State private var isWorking = false
    @State private var isImporterPresented = false
    @State private var resultMessage: String?

    init(environment: AppEnvironment, child: Child, isAppLockEnabled: Bool) {
        self.environment = environment
        self.isAppLockEnabled = isAppLockEnabled
        _holder = State(initialValue: ViewModelHolder(
            environment.container.backupViewModel(child: child, todayEpochDay: Date().epochDay)
        ))
    }

    var body: some View {
        Form {
            Section {
                Button {
                    Task { await export() }
                } label: {
                    Label("Backup erstellen", systemImage: "square.and.arrow.up")
                }
                .disabled(isWorking)
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("\(exportURL.lastPathComponent) sichern", systemImage: "doc.zipper")
                    }
                }
            } header: {
                Text("Export")
            } footer: {
                Text("Eine ZIP-Datei mit allen Einträgen und Originalfotos. Sichere sie z. B. in der Dateien-App.")
            }

            Section {
                Button {
                    isImporterPresented = true
                } label: {
                    Label("Backup importieren", systemImage: "square.and.arrow.down")
                }
                .disabled(isWorking)
            } header: {
                Text("Import")
            } footer: {
                Text("Vorhandene Einträge bleiben erhalten. Bei gleichen Einträgen gewinnt die jeweils neuere Version.")
            }

            Section {
                Button("Auf diesem Gerät zurücksetzen", systemImage: "arrow.counterclockwise") {
                    pendingReset = .device
                }
                Button("Alles endgültig löschen", systemImage: "trash", role: .destructive) {
                    pendingReset = .everything
                }
            } header: {
                Text("Zurücksetzen")
            } footer: {
                Text("„Auf diesem Gerät zurücksetzen“ löscht die lokalen Daten und lädt das Tagebuch neu aus iCloud. „Alles endgültig löschen“ entfernt deine Tagebücher auch aus iCloud – geteilte Tagebücher verschwinden dann auch bei der eingeladenen Person.")
            }
            .disabled(isWorking)
        }
        .overlay {
            if isWorking {
                ProgressView()
                    .controlSize(.large)
            }
        }
        .appBackground()
        .navigationTitle("Backup")
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.zip]) { result in
            if case let .success(url) = result {
                Task { await importArchive(url) }
            }
        }
        .confirmationDialog(
            pendingReset == .everything ? "Alles endgültig löschen?" : "Auf diesem Gerät zurücksetzen?",
            isPresented: Binding(get: { pendingReset != nil }, set: { if !$0 { pendingReset = nil } }),
            titleVisibility: .visible,
            presenting: pendingReset
        ) { scope in
            Button("Erst Backup erstellen") {
                Task { await export() }
            }
            Button(scope == .everything ? "Endgültig löschen" : "Zurücksetzen", role: .destructive) {
                Task { await reset(scope) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { scope in
            switch scope {
            case .device:
                Text("Alle Einträge und Fotos werden von diesem Gerät entfernt und anschließend aus iCloud neu geladen.")
            case .everything:
                Text("Alle Einträge und Fotos werden auf diesem Gerät und in iCloud gelöscht. Das lässt sich nicht rückgängig machen.")
            }
        }
        .alert("Backup", isPresented: Binding(get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(resultMessage ?? "")
        }
    }

    private func export() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let snapshot = try await holder.viewModel.snapshot()
            exportURL = try await Task.detached { try BackupArchive.export(snapshot) }.value
        } catch {
            resultMessage = error.localizedDescription
        }
    }

    private func reset(_ scope: ResetScope) async {
        if isAppLockEnabled, !(await AppLock.authenticate(reason: String(localized: "Daten löschen"))) {
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            try await environment.cloudSync.reset(includingCloud: scope == .everything) {
                try await holder.viewModel.deleteAllLocalData()
                PhotoStore.shared.deleteAll()
            }
            // No result message: with the data gone the app switches to onboarding (or reloads from iCloud).
        } catch {
            resultMessage = String(localized: "Löschen fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    private func importArchive(_ url: URL) async {
        isWorking = true
        defer { isWorking = false }
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let snapshot = try await Task.detached { try BackupArchive.read(zipAt: url) }.value
            let count = try await holder.viewModel.importSnapshot(snapshot: snapshot)
            resultMessage = String(localized: "\(count.intValue) Datensätze importiert.")
        } catch {
            resultMessage = error.localizedDescription
        }
    }
}
