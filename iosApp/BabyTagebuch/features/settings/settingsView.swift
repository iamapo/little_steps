import CloudKit
import Shared
import SwiftUI

struct SettingsView: View {
    let environment: AppEnvironment
    let holder: ViewModelHolder<SettingsViewModel, SettingsUiState>
    @State private var share: CKShare?
    @State private var qrShareURL: URL?
    @State private var shareError: String?
    @State private var isPreparingShare = false
    @State private var accountStatus: CKAccountStatus?
    @State private var pendingChangeCount = 0

    var body: some View {
        let state = holder.state
        let viewModel = holder.viewModel
        NavigationStack {
            Form {
                if let child = state.child {
                    Section("Kind") {
                        NavigationLink {
                            ChildEditorView(environment: environment, existing: child)
                        } label: {
                            if let birthDay = child.birthDay {
                                LabeledContent(child.displayName, value: birthDay.formatted(date: .long, time: .omitted))
                            } else {
                                LabeledContent(child.displayName, value: String(localized: "ET \(child.dueDay?.formatted(date: .long, time: .omitted) ?? "")"))
                            }
                        }
                    }

                    Section {
                        Button {
                            Task { await openSharing(child) }
                        } label: {
                            HStack {
                                Label(
                                    environment.cloudSync.isSharedChild(child.id) ? "Freigabe anzeigen" : "Mit Partner:in teilen",
                                    systemImage: "person.badge.plus"
                                )
                                if isPreparingShare {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(accountStatus != .available || isPreparingShare)
                        if !environment.cloudSync.isSharedChild(child.id) {
                            Button {
                                Task { await openQrSharing(child) }
                            } label: {
                                Label("Per QR-Code teilen", systemImage: "qrcode")
                            }
                            .disabled(accountStatus != .available || isPreparingShare)
                        }
                        LabeledContent("iCloud", value: Self.text(for: accountStatus))
                        if pendingChangeCount > 0 {
                            LabeledContent("Noch nicht in iCloud", value: "\(pendingChangeCount)")
                        }
                    } header: {
                        Text("Gemeinsam führen")
                    } footer: {
                        Text("Beide können Einträge anlegen und bearbeiten. Fotos werden im iCloud-Speicher der Person abgelegt, die das Tagebuch angelegt hat.")
                    }
                }

                Section {
                    Toggle("Erinnerung ans Monatsfoto", isOn: Binding(
                        get: { state.reminderSettings.isEnabled },
                        set: { isOn in
                            Task {
                                let isAllowed = isOn ? await ReminderScheduler.requestAuthorization() : true
                                if isAllowed {
                                    viewModel.setReminderEnabled(isEnabled: isOn)
                                }
                            }
                        }
                    ))
                    if state.reminderSettings.isEnabled {
                        DatePicker("Uhrzeit", selection: Binding(
                            get: {
                                Calendar.current.date(
                                    bySettingHour: Int(state.reminderSettings.hour),
                                    minute: Int(state.reminderSettings.minute),
                                    second: 0,
                                    of: Date()
                                ) ?? Date()
                            },
                            set: { date in
                                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                                viewModel.setReminderTime(hour: Int32(components.hour ?? 10), minute: Int32(components.minute ?? 0))
                            }
                        ), displayedComponents: .hourAndMinute)
                        Toggle("Wöchentlich bis 3 Monate", isOn: Binding(
                            get: { state.reminderSettings.isWeeklyUntilThreeMonths },
                            set: { viewModel.setWeeklyUntilThreeMonths(isEnabled: $0) }
                        ))
                    }
                } header: {
                    Text("Erinnerung")
                } footer: {
                    if state.reminderSettings.isEnabled, let next = state.upcomingReminders.first {
                        Text("Nächste Erinnerung: \(Date(epochDay: next.epochDay).formatted(date: .complete, time: .omitted))")
                    } else {
                        Text("Am Monatstag der Geburt, z. B. jeden 14., wenn dein Baby am 14. geboren ist.")
                    }
                }

                Section("Datenschutz") {
                    Toggle("Mit Face ID sperren", isOn: Binding(
                        get: { state.isAppLockEnabled },
                        set: { isOn in
                            Task {
                                if await AppLock.authenticate(reason: String(localized: "App-Sperre ändern")) {
                                    viewModel.setAppLockEnabled(isEnabled: isOn)
                                }
                            }
                        }
                    ))
                }

                if let child = state.child {
                    Section("Daten") {
                        if child.isBorn, FeatureFlags.shared.isEnabled(.memoryBook) {
                            NavigationLink {
                                MemoryBookView(environment: environment, child: child)
                            } label: {
                                Label("Erinnerungsbuch (PDF)", systemImage: "book.pages")
                            }
                        }
                        NavigationLink {
                            BackupView(environment: environment, child: child, isAppLockEnabled: state.isAppLockEnabled)
                        } label: {
                            Label("Backup & Wiederherstellung", systemImage: "externaldrive")
                        }
                        NavigationLink {
                            DeletedEntriesView(environment: environment, childId: child.id)
                        } label: {
                            Label("Zuletzt gelöscht", systemImage: "trash")
                        }
                    }
                }

                if FeatureFlags.shared.isDeveloperMenuAvailable {
                    Section("Entwickler") {
                        NavigationLink {
                            FeatureFlagsView()
                        } label: {
                            Label("Feature Flags", systemImage: "flag")
                        }
                    }
                }
            }
            .appBackground()
            .navigationTitle("Einstellungen")
            .sheet(item: $share) { share in
                CloudSharingView(share: share, container: environment.cloudSync.container)
                    .ignoresSafeArea()
            }
            .sheet(item: $qrShareURL) { url in
                ShareQrView(url: url)
            }
            .alert("Teilen nicht möglich", isPresented: Binding(get: { shareError != nil }, set: { if !$0 { shareError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(shareError ?? "")
            }
            .task {
                accountStatus = await environment.cloudSync.accountStatus()
                pendingChangeCount = await environment.cloudSync.pendingChangeCount()
            }
        }
    }

    private func openSharing(_ child: Child) async {
        isPreparingShare = true
        defer { isPreparingShare = false }
        do {
            share = try await environment.cloudSync.share(for: child)
        } catch {
            shareError = error.localizedDescription
        }
    }

    private func openQrSharing(_ child: Child) async {
        isPreparingShare = true
        defer { isPreparingShare = false }
        do {
            qrShareURL = try await environment.cloudSync.publicShareURL(for: child)
        } catch {
            shareError = error.localizedDescription
        }
    }

    private static func text(for status: CKAccountStatus?) -> String {
        switch status {
        case .available: String(localized: "Aktiv")
        case .noAccount: String(localized: "Nicht angemeldet")
        case .restricted: String(localized: "Eingeschränkt")
        case .temporarilyUnavailable: String(localized: "Vorübergehend nicht verfügbar")
        case nil: "…"
        default: String(localized: "Unbekannt")
        }
    }
}
