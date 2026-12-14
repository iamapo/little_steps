import Foundation
import Observation
import StoreKit

/// Where the running build comes from; decides the default of each feature flag.
enum BuildChannel {
    case debug
    case testFlight
    case appStore
}

/// Features that are not ready for every build yet.
/// Each has a default per build channel; debug and TestFlight builds can override it in the developer menu.
enum FeatureFlag: String, CaseIterable, Identifiable {
    /// The PDF memory book in the settings.
    case memoryBook
    /// Trimester pages for the pregnancy in the memory book.
    case pregnancyMemoryBook

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .memoryBook: String(localized: "Erinnerungsbuch (PDF)")
        case .pregnancyMemoryBook: String(localized: "Schwangerschaft im Erinnerungsbuch")
        }
    }

    func isEnabledByDefault(in channel: BuildChannel) -> Bool {
        switch self {
        case .memoryBook, .pregnancyMemoryBook: channel != .appStore
        }
    }
}

/// Current flag values. Observable, so views update when a flag is toggled in the developer menu.
@MainActor
@Observable
final class FeatureFlags {
    static let shared = FeatureFlags()

    private(set) var channel: BuildChannel
    private var overrideMap: [String: Bool]
    @ObservationIgnored private let defaults: UserDefaults

    init(
        defaults: UserDefaults = .standard,
        channel: BuildChannel? = nil
    ) {
        self.defaults = defaults
        self.channel = channel ?? Self.launchChannel(defaults: defaults)
        overrideMap = defaults.dictionary(forKey: Key.overrides) as? [String: Bool] ?? [:]
    }

    /// The developer menu exists only outside the App Store.
    var isDeveloperMenuAvailable: Bool {
        channel != .appStore
    }

    func isEnabled(_ flag: FeatureFlag) -> Bool {
        // Overrides only count where the menu exists, so a leftover value never reaches App Store users.
        if isDeveloperMenuAvailable, let value = overrideMap[flag.rawValue] {
            return value
        }
        return flag.isEnabledByDefault(in: channel)
    }

    func setEnabled(
        _ isEnabled: Bool,
        for flag: FeatureFlag
    ) {
        overrideMap[flag.rawValue] = isEnabled
        defaults.set(overrideMap, forKey: Key.overrides)
    }

    func resetOverrides() {
        overrideMap = [:]
        defaults.removeObject(forKey: Key.overrides)
    }

    /// TestFlight builds run in the StoreKit sandbox. Cached, so the next launch knows the channel right away.
    func resolveChannel() async {
        #if !DEBUG
        guard case let .verified(transaction) = try? await AppTransaction.shared else {
            return
        }
        let isTestFlight = transaction.environment == .sandbox
        defaults.set(isTestFlight, forKey: Key.isTestFlight)
        channel = isTestFlight ? .testFlight : .appStore
        #endif
    }

    private static func launchChannel(defaults: UserDefaults) -> BuildChannel {
        #if DEBUG
        .debug
        #else
        defaults.bool(forKey: Key.isTestFlight) ? .testFlight : .appStore
        #endif
    }

    private enum Key {
        static let overrides = "featureFlagOverrides"
        static let isTestFlight = "featureFlagIsTestFlight"
    }
}
