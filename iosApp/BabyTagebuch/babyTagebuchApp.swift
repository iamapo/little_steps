import CloudKit
import Shared
import SwiftUI
import UIKit

/// Long-lived objects shared by all scenes.
final class AppEnvironment {
    static let shared = AppEnvironment()

    let container = AppContainer()
    let cloudSync: CloudKitSync

    private init() {
        cloudSync = CloudKitSync(syncRepository: container.syncRepository)
        container.setCloudSyncGateway(gateway: cloudSync)
        cloudSync.start()
    }
}

@main
struct BabyTagebuchApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView(environment: .shared)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = AppEnvironment.shared
        Task {
            await FeatureFlags.shared.resolveChannel()
        }
        // CKSyncEngine fetches automatically on silent pushes.
        application.registerForRemoteNotifications()
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives accepted CloudKit share invitations (link tapped in Messages/Mail).
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            accept(metadata)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        accept(cloudKitShareMetadata)
    }

    private func accept(_ metadata: CKShare.Metadata) {
        Task {
            await AppEnvironment.shared.cloudSync.acceptShare(metadata)
        }
    }
}
