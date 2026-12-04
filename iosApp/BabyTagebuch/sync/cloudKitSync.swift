import CloudKit
import Foundation
import OSLog
import Shared

/// iOS implementation of `CloudSyncGateway`: mirrors the SQLDelight database into CloudKit with CKSyncEngine.
///
/// - Every child has its own record zone `child-<id>` so the whole diary can be shared with one `CKShare`.
/// - Own children live in the private database, diaries shared with us in the shared database (second engine).
/// - Conflicts: last-write-wins on the `updatedAt` field, decided in Kotlin (`shouldApplyIncoming`).
final class CloudKitSync: NSObject, CloudSyncGateway, @unchecked Sendable {
    static let containerIdentifier = "iCloud.com.iamapo.babytagebuch"

    /// False for unsigned builds (tests, `-disableCloudSync`): CKContainer traps without iCloud entitlements.
    static let isEnabled = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        && !ProcessInfo.processInfo.arguments.contains("-disableCloudSync")

    private(set) lazy var container = CKContainer(identifier: Self.containerIdentifier)
    private let syncRepository: SyncRepository
    private let photoStore = PhotoStore.shared
    private let logger = Logger(subsystem: "com.iamapo.babytagebuch", category: "sync")
    private let stateStore = SyncStateStore()

    private var privateEngine: CKSyncEngine?
    private var sharedEngine: CKSyncEngine?
    /// Last known server records (system fields) so updates don't run into `serverRecordChanged`.
    private var knownRecordMap: [CKRecord.ID: CKRecord] = [:]
    private let lock = NSLock()

    init(syncRepository: SyncRepository) {
        self.syncRepository = syncRepository
        super.init()
    }

    func start() {
        guard Self.isEnabled else { return }
        privateEngine = makeEngine(database: container.privateCloudDatabase, scope: .private)
        sharedEngine = makeEngine(database: container.sharedCloudDatabase, scope: .shared)
        localChangesAvailable()
    }

    private func makeEngine(database: CKDatabase, scope: CKDatabase.Scope) -> CKSyncEngine {
        var configuration = CKSyncEngine.Configuration(
            database: database,
            stateSerialization: stateStore.serialization(for: scope),
            delegate: self
        )
        configuration.automaticallySync = true
        return CKSyncEngine(configuration)
    }

    func fetchChanges() async {
        for engine in [privateEngine, sharedEngine].compactMap({ $0 }) {
            do {
                try await engine.fetchChanges()
            } catch {
                logger.error("fetchChanges failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - CloudSyncGateway

    func localChangesAvailable() {
        Task {
            do {
                let changes = try await syncRepository.pendingChanges()
                for change in changes {
                    enqueue(.saveRecord(recordID(kind: change.kind, id: change.id, childId: change.childId)), childId: change.childId)
                }
            } catch {
                logger.error("Reading pending changes failed: \(error.localizedDescription)")
            }
        }
    }

    func recordsPurged(records: [SyncChange]) {
        for change in records {
            enqueue(.deleteRecord(recordID(kind: change.kind, id: change.id, childId: change.childId)), childId: change.childId)
        }
    }

    // MARK: - Zones

    var isSharedChild: (String) -> Bool {
        { [stateStore] childId in stateStore.sharedZone(childId: childId) != nil }
    }

    func zoneID(childId: String) -> CKRecordZone.ID {
        stateStore.sharedZone(childId: childId)
            ?? CKRecordZone.ID(zoneName: Self.zoneName(childId: childId), ownerName: CKCurrentUserDefaultName)
    }

    static func zoneName(childId: String) -> String {
        "child-\(childId)"
    }

    static func childId(zoneID: CKRecordZone.ID) -> String? {
        let prefix = "child-"
        guard zoneID.zoneName.hasPrefix(prefix) else {
            return nil
        }
        return String(zoneID.zoneName.dropFirst(prefix.count))
    }

    private func engine(childId: String) -> CKSyncEngine? {
        stateStore.sharedZone(childId: childId) == nil ? privateEngine : sharedEngine
    }

    private func enqueue(_ change: CKSyncEngine.PendingRecordZoneChange, childId: String) {
        guard let engine = engine(childId: childId) else {
            return
        }
        let zoneID = zoneID(childId: childId)
        if engine === privateEngine, !stateStore.isZoneSaved(zoneID.zoneName) {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        }
        engine.state.add(pendingRecordZoneChanges: [change])
    }

    // MARK: - Record mapping

    private func recordID(kind: RecordKind, id: String, childId: String) -> CKRecord.ID {
        CKRecord.ID(recordName: "\(kind.name.lowercased())_\(id)", zoneID: zoneID(childId: childId))
    }

    private static func parse(_ recordID: CKRecord.ID) -> (kind: RecordKind, id: String)? {
        let parts = recordID.recordName.split(separator: "_", maxSplits: 1).map(String.init)
        guard parts.count == 2 else {
            return nil
        }
        switch parts[0] {
        case "child": return (.child, parts[1])
        case "entry": return (.entry, parts[1])
        case "photo": return (.photo, parts[1])
        default: return nil
        }
    }

    private func knownRecord(_ recordID: CKRecord.ID) -> CKRecord? {
        lock.withLock { knownRecordMap[recordID] }
    }

    private func remember(_ record: CKRecord) {
        lock.withLock { knownRecordMap[record.recordID] = record }
    }

    private func rememberCreators(_ records: [CKRecord]) {
        var creatorMap: [String: String] = [:]
        for record in records {
            if let creator = record.creatorUserRecordID?.recordName {
                creatorMap[record.recordID.recordName] = creator
            }
        }
        stateStore.setCreators(creatorMap)
    }

    private func forget(_ recordID: CKRecord.ID) {
        lock.withLock { _ = knownRecordMap.removeValue(forKey: recordID) }
    }

    /// Builds the CKRecord for a pending local change, or nil if the row no longer exists.
    private func buildRecord(_ recordID: CKRecord.ID) async -> CKRecord? {
        guard let (kind, id) = Self.parse(recordID) else {
            return nil
        }
        let recordType = kind.name.capitalized
        let record = knownRecord(recordID) ?? CKRecord(recordType: recordType, recordID: recordID)
        do {
            switch kind {
            case .child:
                guard let child = try await syncRepository.child(id: id) else { return nil }
                record["name"] = child.name
                record["birthDateEpochDay"] = child.birthDateEpochDay?.int64Value
                record["dueDateEpochDay"] = child.dueDateEpochDay?.int64Value
                record["updatedAt"] = child.updatedAt
                record["deletedAt"] = child.deletedAt?.int64Value
            case .entry:
                guard let entry = try await syncRepository.entry(id: id) else { return nil }
                record["childId"] = entry.childId
                record["type"] = entry.type.name
                record["occurredAt"] = entry.occurredAt
                record["title"] = entry.title
                record["note"] = entry.note
                record["isMonthlyPhoto"] = entry.isMonthlyPhoto
                record["weightGrams"] = entry.weightGrams?.int64Value
                record["heightMm"] = entry.heightMm?.int64Value
                record["headCircumferenceMm"] = entry.headCircumferenceMm?.int64Value
                record["drawing"] = entry.drawing
                record["updatedAt"] = entry.updatedAt
                record["deletedAt"] = entry.deletedAt?.int64Value
            case .photo:
                guard let photo = try await syncRepository.photo(id: id) else { return nil }
                record["childId"] = photo.childId
                record["ownerId"] = photo.ownerId
                record["fileName"] = photo.fileName
                record["sortIndex"] = Int64(photo.sortIndex)
                record["updatedAt"] = photo.updatedAt
                record["deletedAt"] = photo.deletedAt?.int64Value
                record["latitude"] = photo.latitude?.doubleValue
                record["longitude"] = photo.longitude?.doubleValue
                // Tombstones drop the asset right away to free the owner's iCloud storage.
                if photo.deletedAt != nil {
                    record["asset"] = nil
                } else if photoStore.exists(photo.fileName) {
                    record["asset"] = CKAsset(fileURL: photoStore.url(for: photo.fileName))
                } else {
                    // Never overwrite a server asset with nothing; the row stays dirty and is retried on the next start.
                    logger.error("Photo \(id) has no file, upload skipped")
                    return nil
                }
            default:
                return nil
            }
        } catch {
            logger.error("Building record failed: \(error.localizedDescription)")
            return nil
        }
        return record
    }

    /// Applies a fetched record locally (last-write-wins in Kotlin).
    private func apply(_ record: CKRecord) async {
        guard let (kind, id) = Self.parse(record.recordID),
              let childId = Self.childId(zoneID: record.recordID.zoneID)
        else {
            return
        }
        remember(record)
        let updatedAt = record["updatedAt"] as? Int64 ?? 0
        let deletedAt = KotlinLong.from(record["deletedAt"] as? Int64)
        do {
            switch kind {
            case .child:
                let child = Child(
                    id: id,
                    name: record["name"] as? String ?? "",
                    birthDateEpochDay: KotlinLong.from(record["birthDateEpochDay"] as? Int64),
                    updatedAt: updatedAt,
                    deletedAt: deletedAt,
                    dueDateEpochDay: KotlinLong.from(record["dueDateEpochDay"] as? Int64)
                )
                _ = try await syncRepository.applyRemoteChild(child: child)
            case .entry:
                let typeName = record["type"] as? String ?? ""
                let type = [EntryType.photo, .measurement, .milestone, .note].first { $0.name == typeName } ?? .milestone
                let entry = Entry(
                    id: id,
                    childId: childId,
                    type: type,
                    occurredAt: record["occurredAt"] as? Int64 ?? 0,
                    title: record["title"] as? String ?? "",
                    note: record["note"] as? String ?? "",
                    isMonthlyPhoto: (record["isMonthlyPhoto"] as? Int64 ?? 0) != 0,
                    weightGrams: KotlinInt.from((record["weightGrams"] as? Int64).map(Int.init)),
                    heightMm: KotlinInt.from((record["heightMm"] as? Int64).map(Int.init)),
                    headCircumferenceMm: KotlinInt.from((record["headCircumferenceMm"] as? Int64).map(Int.init)),
                    updatedAt: updatedAt,
                    deletedAt: deletedAt,
                    photos: [],
                    drawing: record["drawing"] as? String
                )
                _ = try await syncRepository.applyRemoteEntry(entry: entry)
            case .photo:
                let fileName = record["fileName"] as? String ?? "\(id).heic"
                let photo = Photo(
                    id: id,
                    childId: childId,
                    ownerId: record["ownerId"] as? String ?? "",
                    fileName: fileName,
                    sortIndex: Int32(record["sortIndex"] as? Int64 ?? 0),
                    updatedAt: updatedAt,
                    deletedAt: deletedAt,
                    latitude: KotlinDouble.from(record["latitude"] as? Double),
                    longitude: KotlinDouble.from(record["longitude"] as? Double)
                )
                // File first, so the UI never shows a row whose image is missing for long.
                if let asset = record["asset"] as? CKAsset, let url = asset.fileURL, !photoStore.exists(fileName) {
                    try photoStore.importFile(at: url, as: fileName)
                    await MainActor.run {
                        NotificationCenter.default.post(name: .photoFileArrived, object: fileName)
                    }
                }
                _ = try await syncRepository.applyRemotePhoto(photo: photo)
            default:
                break
            }
        } catch {
            logger.error("Applying record failed: \(error.localizedDescription)")
        }
    }
}

// MARK: - CKSyncEngineDelegate

extension CloudKitSync: CKSyncEngineDelegate {
    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // Engines dropped by `reset` may still deliver events; they must not write old state back.
        guard syncEngine === privateEngine || syncEngine === sharedEngine else { return }
        let isShared = syncEngine === sharedEngine
        switch event {
        case let .stateUpdate(update):
            stateStore.save(update.stateSerialization, for: isShared ? .shared : .private)

        case let .accountChange(change):
            handleAccountChange(change)

        case let .fetchedDatabaseChanges(changes):
            for modification in changes.modifications where isShared {
                if let childId = Self.childId(zoneID: modification.zoneID) {
                    stateStore.setSharedZone(modification.zoneID, childId: childId)
                }
            }
            for deletion in changes.deletions {
                await handleZoneDeleted(deletion.zoneID, isShared: isShared, reason: deletion.reason)
            }

        case let .fetchedRecordZoneChanges(changes):
            for modification in changes.modifications {
                if isShared, let childId = Self.childId(zoneID: modification.record.recordID.zoneID) {
                    stateStore.setSharedZone(modification.record.recordID.zoneID, childId: childId)
                }
            }
            // Parents before children so a fresh device gets a consistent picture.
            let order: [String: Int] = ["Child": 0, "Entry": 1, "Photo": 2]
            let records = changes.modifications.map(\.record).sorted {
                order[$0.recordType, default: 3] < order[$1.recordType, default: 3]
            }
            rememberCreators(records)
            for record in records {
                await apply(record)
            }
            for deletion in changes.deletions {
                forget(deletion.recordID)
                guard let (kind, id) = Self.parse(deletion.recordID) else { continue }
                if let fileNames = try? await syncRepository.deleteLocally(kind: kind, id: id) {
                    photoStore.delete(fileNames)
                }
            }

        case let .sentDatabaseChanges(sent):
            for zone in sent.savedZones {
                stateStore.markZoneSaved(zone.zoneID.zoneName)
            }
            for failure in sent.failedZoneSaves {
                logger.error("Zone save failed: \(failure.error.localizedDescription)")
            }

        case let .sentRecordZoneChanges(sent):
            rememberCreators(sent.savedRecords)
            for record in sent.savedRecords {
                remember(record)
                guard let (kind, id) = Self.parse(record.recordID) else { continue }
                let updatedAt = record["updatedAt"] as? Int64 ?? 0
                try? await syncRepository.markSynced(kind: kind, id: id, updatedAt: updatedAt)
            }
            for failure in sent.failedRecordSaves {
                await handleFailedSave(failure, engine: syncEngine)
            }
            for (recordID, error) in sent.failedRecordDeletes {
                logger.error("Delete failed for \(recordID.recordName): \(error.localizedDescription)")
            }

        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { [weak self] recordID in
            guard let self else { return nil }
            let record = await self.buildRecord(recordID)
            if record == nil {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            }
            return record
        }
    }

    private func handleFailedSave(_ failure: CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave, engine: CKSyncEngine) async {
        let recordID = failure.record.recordID
        switch failure.error.code {
        case .serverRecordChanged:
            guard let serverRecord = failure.error.serverRecord else { return }
            let localUpdatedAt = failure.record["updatedAt"] as? Int64 ?? 0
            let serverUpdatedAt = serverRecord["updatedAt"] as? Int64 ?? 0
            remember(serverRecord)
            if serverUpdatedAt >= localUpdatedAt {
                // Server wins: take its version; our row is then clean.
                await apply(serverRecord)
                if let (kind, id) = Self.parse(recordID) {
                    try? await syncRepository.markSynced(kind: kind, id: id, updatedAt: serverUpdatedAt)
                }
            } else {
                // We win: retry on top of the server's system fields.
                engine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            }
        case .zoneNotFound:
            stateStore.markZoneUnsaved(recordID.zoneID.zoneName)
            if engine === privateEngine {
                engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: recordID.zoneID))])
            }
            forget(recordID)
            engine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
        case .unknownItem:
            forget(recordID)
            engine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .notAuthenticated, .operationCancelled, .requestRateLimited:
            // CKSyncEngine retries these itself.
            break
        default:
            logger.error("Save failed for \(recordID.recordName): \(failure.error.localizedDescription)")
        }
    }

    private func handleZoneDeleted(
        _ zoneID: CKRecordZone.ID,
        isShared: Bool,
        reason: CKDatabase.DatabaseChange.Deletion.Reason
    ) async {
        guard let childId = Self.childId(zoneID: zoneID) else { return }
        stateStore.markZoneUnsaved(zoneID.zoneName)
        // Shared: share was stopped or left. Own zone with `.deleted`: another own device chose "Alles löschen".
        if isShared || reason == .deleted {
            stateStore.removeSharedZone(childId: childId)
            if let fileNames = try? await syncRepository.deleteChildLocally(childId: childId) {
                photoStore.delete(fileNames)
            }
        } else {
            // Own zone purged (e.g. iCloud data reset in the system settings): upload everything again.
            try? await syncRepository.markChildDirty(childId: childId)
            localChangesAvailable()
        }
    }

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) {
        switch change.changeType {
        case .signIn:
            localChangesAvailable()
        case .signOut, .switchAccounts:
            // Local data stays on the device; sync state of the old account is discarded.
            stateStore.reset()
            lock.withLock { knownRecordMap.removeAll() }
            start()
        @unknown default:
            break
        }
    }
}

// MARK: - Reset

extension CloudKitSync {
    /// Stops sync, runs `wipeLocal` and starts again with empty sync state.
    /// - Parameter includingCloud: false → the next sync downloads everything again ("neu laden").
    ///   true → own diaries are deleted in iCloud (incl. their shares) and shared diaries are left first;
    ///   if that fails, nothing is wiped locally.
    func reset(includingCloud: Bool, wipeLocal: () async throws -> Void) async throws {
        if includingCloud {
            try await deleteCloudData()
        }
        let engines = [privateEngine, sharedEngine].compactMap { $0 }
        privateEngine = nil
        sharedEngine = nil
        for engine in engines {
            await engine.cancelOperations()
        }
        stateStore.reset()
        lock.withLock { knownRecordMap.removeAll() }
        // Sync must run again even if wiping failed.
        defer { start() }
        try await wipeLocal()
    }

    private func deleteCloudData() async throws {
        guard Self.isEnabled, try await container.accountStatus() != .noAccount else { return }
        for database in [container.privateCloudDatabase, container.sharedCloudDatabase] {
            // In the shared database deleting a zone means leaving the share; the owner's data stays.
            let zoneIDs = try await database.allRecordZones().map(\.zoneID).filter { Self.childId(zoneID: $0) != nil }
            guard !zoneIDs.isEmpty else { continue }
            let result = try await database.modifyRecordZones(saving: [], deleting: zoneIDs)
            for (_, deletion) in result.deleteResults {
                do {
                    try deletion.get()
                } catch let error as CKError where error.code == .zoneNotFound {
                    continue
                }
            }
        }
    }
}

// MARK: - Sharing

extension CloudKitSync {
    /// Returns the existing zone-wide share of an own child or creates one.
    func share(for child: Child) async throws -> CKShare {
        guard Self.isEnabled else { throw CKError(.notAuthenticated) }
        if let sharedZoneID = stateStore.sharedZone(childId: child.id) {
            // Participant: only the owner's share exists; it lets us view participants or leave.
            let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: sharedZoneID)
            guard let share = try await container.sharedCloudDatabase.record(for: shareID) as? CKShare else {
                throw CKError(.unknownItem)
            }
            return share
        }
        let database = container.privateCloudDatabase
        let zoneID = zoneID(childId: child.id)
        let zone = CKRecordZone(zoneID: zoneID)
        _ = try await database.modifyRecordZones(saving: [zone], deleting: [])
        stateStore.markZoneSaved(zoneID.zoneName)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        if let existing = try? await database.record(for: shareID) as? CKShare {
            return existing
        }
        let share = CKShare(recordZoneID: zoneID)
        share[CKShare.SystemFieldKey.title] = child.displayName
        share.publicPermission = .none
        let result = try await database.modifyRecords(saving: [share], deleting: [])
        if let saved = try result.saveResults[shareID]?.get() as? CKShare {
            return saved
        }
        return share
    }

    /// Opens the owner's share to anyone with the link (read & write) and returns that link for the QR code.
    func publicShareURL(for child: Child) async throws -> URL {
        guard stateStore.sharedZone(childId: child.id) == nil else {
            // Only the owner may change the share's permissions.
            throw CKError(.permissionFailure)
        }
        var share = try await share(for: child)
        if share.publicPermission != .readWrite {
            share.publicPermission = .readWrite
            let result = try await container.privateCloudDatabase.modifyRecords(saving: [share], deleting: [])
            if let saved = try result.saveResults[share.recordID]?.get() as? CKShare {
                share = saved
            }
        }
        guard let url = share.url else { throw CKError(.unknownItem) }
        return url
    }

    /// Who wrote what in a shared diary; nil while nobody else has joined, so solo users see no bylines.
    func authors(for child: Child) async -> DiaryAuthors? {
        guard Self.isEnabled else { return nil }
        let isParticipant = stateStore.sharedZone(childId: child.id) != nil
        let database = isParticipant ? container.sharedCloudDatabase : container.privateCloudDatabase
        let zoneID = zoneID(childId: child.id)
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        // Fetch only: `share(for:)` would create a share for diaries that were never shared.
        guard let share = try? await database.record(for: shareID) as? CKShare else { return nil }
        let participants = share.participants.filter { $0.acceptanceStatus == .accepted }
        guard participants.count > 1 else { return nil }
        await backfillCreators(zoneID: zoneID, database: database)

        var meSet: Set<String> = [CKCurrentUserDefaultName]
        if let ownID = try? await container.userRecordID() {
            meSet.insert(ownID.recordName)
        }
        if let currentID = share.currentUserParticipant?.userIdentity.userRecordID {
            meSet.insert(currentID.recordName)
        }
        var nameMap: [String: String] = [:]
        for participant in participants {
            guard let recordName = participant.userIdentity.userRecordID?.recordName else { continue }
            nameMap[recordName] = participant.userIdentity.nameComponents
                .map { PersonNameComponentsFormatter.localizedString(from: $0, style: .short) }
                .flatMap { $0.isEmpty ? nil : $0 }
        }
        let myName = share.currentUserParticipant?.userIdentity.nameComponents
            .map { PersonNameComponentsFormatter.localizedString(from: $0, style: .short) }
        return DiaryAuthors(meSet: meSet, nameMap: nameMap, myName: myName) { [stateStore] recordName in
            stateStore.creator(recordName: recordName)
        }
    }

    /// One-time fetch of system fields only, for records synced before creators were tracked.
    private func backfillCreators(zoneID: CKRecordZone.ID, database: CKDatabase) async {
        guard !stateStore.isCreatorBackfilled(zoneID.zoneName) else { return }
        var token: CKServerChangeToken?
        do {
            var isMoreComing = true
            while isMoreComing {
                let changes = try await database.recordZoneChanges(inZoneWith: zoneID, since: token, desiredKeys: [])
                rememberCreators(changes.modificationResultsByID.values.compactMap { try? $0.get().record })
                token = changes.changeToken
                isMoreComing = changes.moreComing
            }
            stateStore.markCreatorBackfilled(zoneID.zoneName)
        } catch {
            logger.error("Backfilling creators failed: \(error.localizedDescription)")
        }
    }

    func acceptShare(_ metadata: CKShare.Metadata) async {
        guard Self.isEnabled else { return }
        do {
            _ = try await container.accept(metadata)
            await fetchChanges()
        } catch {
            logger.error("Accepting share failed: \(error.localizedDescription)")
        }
    }

    /// Local rows not yet confirmed by iCloud; they are lost if the app is deleted now.
    func pendingChangeCount() async -> Int {
        (try? await syncRepository.pendingChanges().count) ?? 0
    }

    func accountStatus() async -> CKAccountStatus {
        guard Self.isEnabled else { return .couldNotDetermine }
        return (try? await container.accountStatus()) ?? .couldNotDetermine
    }
}
