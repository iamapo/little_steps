import CloudKit
import Foundation

/// Persists CKSyncEngine state and the zone bookkeeping in Application Support.
final class SyncStateStore: @unchecked Sendable {
    private struct SharedZone: Codable {
        let zoneName: String
        let ownerName: String
    }

    private struct Bookkeeping: Codable {
        var savedZoneSet: Set<String> = []
        var sharedZoneMap: [String: SharedZone] = [:]
        /// Record name → creator's user record name. Optional so older bookkeeping files still decode.
        var creatorMap: [String: String]?
        /// Zones whose creators were fetched once for records synced before creators were tracked.
        var backfilledZoneSet: Set<String>?
    }

    private let directory: URL
    private let lock = NSLock()
    private var bookkeeping: Bookkeeping

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("Sync", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("bookkeeping.json")
        bookkeeping = (try? JSONDecoder().decode(Bookkeeping.self, from: Data(contentsOf: url))) ?? Bookkeeping()
    }

    // MARK: Engine state

    private func stateURL(_ scope: CKDatabase.Scope) -> URL {
        directory.appendingPathComponent(scope == .shared ? "engine-shared.json" : "engine-private.json")
    }

    func serialization(for scope: CKDatabase.Scope) -> CKSyncEngine.State.Serialization? {
        guard let data = try? Data(contentsOf: stateURL(scope)) else {
            return nil
        }
        return try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: data)
    }

    func save(_ serialization: CKSyncEngine.State.Serialization, for scope: CKDatabase.Scope) {
        guard let data = try? JSONEncoder().encode(serialization) else {
            return
        }
        try? data.write(to: stateURL(scope), options: .atomic)
    }

    func reset() {
        lock.withLock {
            bookkeeping = Bookkeeping()
            persist()
        }
        try? FileManager.default.removeItem(at: stateURL(.private))
        try? FileManager.default.removeItem(at: stateURL(.shared))
    }

    // MARK: Zones

    func isZoneSaved(_ zoneName: String) -> Bool {
        lock.withLock { bookkeeping.savedZoneSet.contains(zoneName) }
    }

    func markZoneSaved(_ zoneName: String) {
        mutate { $0.savedZoneSet.insert(zoneName) }
    }

    func markZoneUnsaved(_ zoneName: String) {
        mutate { $0.savedZoneSet.remove(zoneName) }
    }

    func sharedZone(childId: String) -> CKRecordZone.ID? {
        lock.withLock {
            bookkeeping.sharedZoneMap[childId].map { CKRecordZone.ID(zoneName: $0.zoneName, ownerName: $0.ownerName) }
        }
    }

    func setSharedZone(_ zoneID: CKRecordZone.ID, childId: String) {
        guard sharedZone(childId: childId) != zoneID else {
            return
        }
        mutate { $0.sharedZoneMap[childId] = SharedZone(zoneName: zoneID.zoneName, ownerName: zoneID.ownerName) }
    }

    func removeSharedZone(childId: String) {
        mutate { $0.sharedZoneMap.removeValue(forKey: childId) }
    }

    // MARK: Creators

    func creator(recordName: String) -> String? {
        lock.withLock { bookkeeping.creatorMap?[recordName] }
    }

    func setCreators(_ creatorMap: [String: String]) {
        guard !creatorMap.isEmpty else {
            return
        }
        mutate { $0.creatorMap = ($0.creatorMap ?? [:]).merging(creatorMap) { _, new in new } }
    }

    func isCreatorBackfilled(_ zoneName: String) -> Bool {
        lock.withLock { bookkeeping.backfilledZoneSet?.contains(zoneName) == true }
    }

    func markCreatorBackfilled(_ zoneName: String) {
        mutate { $0.backfilledZoneSet = ($0.backfilledZoneSet ?? []).union([zoneName]) }
    }

    private func mutate(_ change: (inout Bookkeeping) -> Void) {
        lock.withLock {
            change(&bookkeeping)
            persist()
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(bookkeeping) else {
            return
        }
        try? data.write(to: directory.appendingPathComponent("bookkeeping.json"), options: .atomic)
    }
}
