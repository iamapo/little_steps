import Shared
import SwiftUI

struct RootView: View {
    let environment: AppEnvironment
    @State private var holder: ViewModelHolder<AppViewModel, AppUiState>
    @State private var isLocked = true
    @Environment(\.scenePhase) private var scenePhase

    init(environment: AppEnvironment) {
        self.environment = environment
        _holder = State(initialValue: ViewModelHolder(environment.container.appViewModel()))
    }

    var body: some View {
        let state = holder.state
        ZStack {
            if state.isLoading {
                ProgressView()
            } else if let child = state.child {
                MainTabView(
                    environment: environment,
                    child: child,
                    children: state.children,
                    onSelectChild: { holder.viewModel.selectChild(childId: $0) }
                )
                .id(child.id)
            } else {
                NavigationStack {
                    ChildEditorView(environment: environment, existing: nil)
                }
            }
            if state.isAppLockEnabled, isLocked {
                AppLockView { isLocked = false }
                    .transition(.opacity)
            }
        }
        .animation(.default, value: isLocked)
        #if DEBUG
        .task(id: "\(state.isLoading)-\(state.child?.id ?? "")") { DebugSeed.runIfRequested(environment: environment, state: state) }
        #endif
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                isLocked = true
            case .active:
                Task { await refresh() }
            default:
                break
            }
        }
    }

    private func refresh() async {
        await environment.cloudSync.fetchChanges()
        if let fileNames = try? await holder.viewModel.purgeExpired() {
            PhotoStore.shared.delete(fileNames)
        }
    }
}

struct MainTabView: View {
    let environment: AppEnvironment
    let child: Child
    let children: [Child]
    let onSelectChild: (String) -> Void
    @State private var diary: ViewModelHolder<DiaryViewModel, DiaryUiState>
    @State private var settings: ViewModelHolder<SettingsViewModel, SettingsUiState>
    @State private var selectedTab = MainTabView.initialTab

    init(environment: AppEnvironment, child: Child, children: [Child], onSelectChild: @escaping (String) -> Void) {
        self.environment = environment
        self.child = child
        self.children = children
        self.onSelectChild = onSelectChild
        let container = environment.container
        _diary = State(initialValue: ViewModelHolder(container.diaryViewModel(childId: child.id)))
        _settings = State(initialValue: ViewModelHolder(container.settingsViewModel(childId: child.id, todayEpochDay: Date().epochDay)))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Tagebuch", systemImage: "book", value: 0) {
                DiaryView(environment: environment, holder: diary, children: children, onSelectChild: onSelectChild)
            }
            Tab("Monatsfotos", systemImage: "square.grid.2x2", value: 1) {
                MonthlyGalleryView(environment: environment, holder: diary)
            }
            Tab("Wachstum", systemImage: "chart.xyaxis.line", value: 2) {
                GrowthView(environment: environment, child: child)
            }
            Tab("Orte", systemImage: "map", value: 3) {
                PlacesView(environment: environment, holder: diary)
            }
            Tab("Einstellungen", systemImage: "gearshape", value: 4) {
                SettingsView(environment: environment, holder: settings)
            }
        }
        .task(id: settings.state) {
            await ReminderScheduler.reschedule(state: settings.state)
        }
    }
}

extension MainTabView {
    /// DEBUG: `-tab <n>` opens a tab directly for simulator screenshots.
    static var initialTab: Int {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-tab"), index + 1 < arguments.count {
            return Int(arguments[index + 1]) ?? 0
        }
        #endif
        return 0
    }
}
