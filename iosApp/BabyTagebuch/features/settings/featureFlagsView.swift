import SwiftUI

/// Developer menu (debug and TestFlight only): turns feature flags on and off on this device.
struct FeatureFlagsView: View {
    private let flags = FeatureFlags.shared

    var body: some View {
        Form {
            Section {
                ForEach(FeatureFlag.allCases) { flag in
                    Toggle(flag.title, isOn: Binding(
                        get: { flags.isEnabled(flag) },
                        set: { flags.setEnabled($0, for: flag) }
                    ))
                }
            } footer: {
                Text("Gilt nur auf diesem Gerät. Im App Store greifen immer die Standardwerte.")
            }

            Section {
                Button("Auf Standard zurücksetzen", role: .destructive) {
                    flags.resetOverrides()
                }
            }
        }
        .appBackground()
        .navigationTitle("Feature Flags")
    }
}
