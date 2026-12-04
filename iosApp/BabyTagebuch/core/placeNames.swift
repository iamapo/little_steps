import CoreLocation
import Observation
import Shared

/// Town names for photo coordinates via Apple's reverse geocoder, cached in UserDefaults.
/// Only coordinates are synced; names are looked up per device when first shown.
@MainActor
@Observable
final class PlaceNames {
    static let shared = PlaceNames()

    private static let defaultsKey = "placeNames"
    private var nameMap: [String: String]
    @ObservationIgnored private var pendingKeys: [String] = []
    @ObservationIgnored private var isResolving = false
    @ObservationIgnored private let geocoder = CLGeocoder()

    private init() {
        nameMap = UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:]
    }

    /// Cached name, nil until `resolve` found one.
    func name(for coordinate: CLLocationCoordinate2D) -> String? {
        nameMap[Self.key(for: coordinate)]
    }

    /// Queues lookups for unknown coordinates; CLGeocoder handles one request at a time.
    func resolve(_ coordinates: [CLLocationCoordinate2D]) async {
        for coordinate in coordinates {
            let key = Self.key(for: coordinate)
            if nameMap[key] == nil, !pendingKeys.contains(key) {
                pendingKeys.append(key)
            }
        }
        guard !isResolving else { return }
        isResolving = true
        defer { isResolving = false }
        while let key = pendingKeys.first {
            guard let location = Self.location(for: key),
                  let placemark = try? await geocoder.reverseGeocodeLocation(location).first else {
                // Offline or rate limited: drop the queue and retry the next time the places are shown.
                pendingKeys.removeAll()
                return
            }
            pendingKeys.removeFirst()
            nameMap[key] = placemark.locality ?? placemark.name ?? placemark.administrativeArea ?? "–"
            UserDefaults.standard.set(nameMap, forKey: Self.defaultsKey)
        }
    }

    /// About 100 m precision, so photos from the same spot share one lookup.
    private static func key(for coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.3f,%.3f", coordinate.latitude, coordinate.longitude)
    }

    private static func location(for key: String) -> CLLocation? {
        let parts = key.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 2 else { return nil }
        return CLLocation(latitude: parts[0], longitude: parts[1])
    }
}

extension Photo {
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude.doubleValue, longitude: longitude.doubleValue)
    }
}

extension Entry {
    /// Location of the first photo that has one.
    var coordinate: CLLocationCoordinate2D? {
        photos.lazy.compactMap(\.coordinate).first
    }
}
