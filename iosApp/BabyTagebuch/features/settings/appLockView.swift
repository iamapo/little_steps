import LocalAuthentication
import SwiftUI

enum AppLock {
    /// Face ID / Touch ID with device passcode fallback.
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode set: locking is impossible, don't lock the user out.
            return true
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

struct AppLockView: View {
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.tint)
                Text("Little Steps ist gesperrt")
                    .font(.title3.bold())
                Button("Entsperren") { Task { await unlock() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .task { await unlock() }
    }

    private func unlock() async {
        if await AppLock.authenticate(reason: String(localized: "Tagebuch entsperren")) {
            onUnlock()
        }
    }
}
