import Foundation
import Shared

/// Backup format: ZIP with `diary.json` and `photos/<fileName>`.
enum BackupArchive {
    /// 2: optional birth date + due date (pregnancy diary).
    static let schemaVersion = 2

    struct Document: Codable {
        var schemaVersion: Int
        var exportedAt: Date
        var children: [ChildDto]
        var entries: [EntryDto]
        var photos: [PhotoDto]
    }

    struct ChildDto: Codable {
        var id: String
        var name: String
        var birthDateEpochDay: Int64?
        var updatedAt: Int64
        var deletedAt: Int64?
        var dueDateEpochDay: Int64?
    }

    struct EntryDto: Codable {
        var id: String
        var childId: String
        var type: String
        var occurredAt: Int64
        var title: String
        var note: String
        var isMonthlyPhoto: Bool
        var weightGrams: Int?
        var heightMm: Int?
        var headCircumferenceMm: Int?
        var updatedAt: Int64
        var deletedAt: Int64?
        // Optional, so backups from before the handwritten note still decode.
        var drawing: String?
    }

    struct PhotoDto: Codable {
        var id: String
        var childId: String
        var ownerId: String
        var fileName: String
        var sortIndex: Int
        var updatedAt: Int64
        var deletedAt: Int64?
        // Optional, so backups from before the location field still decode.
        var latitude: Double?
        var longitude: Double?
    }

    enum ArchiveError: LocalizedError {
        case missingDiary
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .missingDiary: String(localized: "Die Datei ist kein Little-Steps-Backup.")
            case let .unsupportedVersion(version): String(localized: "Dieses Backup (Version \(version)) ist zu neu für diese App-Version.")
            }
        }
    }

    // MARK: Export

    /// Writes the archive to a temporary .zip file and returns its URL.
    static func export(_ snapshot: DiarySnapshot) throws -> URL {
        let fileManager = FileManager.default
        let stamp = Date().formatted(.iso8601.year().month().day())
        let root = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("LittleSteps-Backup-\(stamp)", isDirectory: true)
        let photoFolder = folder.appendingPathComponent("photos", isDirectory: true)
        try fileManager.createDirectory(at: photoFolder, withIntermediateDirectories: true)

        let document = Document(
            schemaVersion: schemaVersion,
            exportedAt: Date(),
            children: snapshot.children.map {
                ChildDto(
                    id: $0.id, name: $0.name, birthDateEpochDay: $0.birthDateEpochDay?.int64Value,
                    updatedAt: $0.updatedAt, deletedAt: $0.deletedAt?.int64Value, dueDateEpochDay: $0.dueDateEpochDay?.int64Value
                )
            },
            entries: snapshot.entries.map {
                EntryDto(
                    id: $0.id, childId: $0.childId, type: $0.type.name, occurredAt: $0.occurredAt,
                    title: $0.title, note: $0.note, isMonthlyPhoto: $0.isMonthlyPhoto,
                    weightGrams: $0.weightGrams.map { Int($0.int32Value) },
                    heightMm: $0.heightMm.map { Int($0.int32Value) },
                    headCircumferenceMm: $0.headCircumferenceMm.map { Int($0.int32Value) },
                    updatedAt: $0.updatedAt, deletedAt: $0.deletedAt?.int64Value, drawing: $0.drawing
                )
            },
            photos: snapshot.photos.map {
                PhotoDto(
                    id: $0.id, childId: $0.childId, ownerId: $0.ownerId, fileName: $0.fileName,
                    sortIndex: Int($0.sortIndex), updatedAt: $0.updatedAt, deletedAt: $0.deletedAt?.int64Value,
                    latitude: $0.latitude?.doubleValue, longitude: $0.longitude?.doubleValue
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(document).write(to: folder.appendingPathComponent("diary.json"))

        for photo in snapshot.photos where photo.deletedAt == nil && PhotoStore.shared.exists(photo.fileName) {
            try fileManager.copyItem(
                at: PhotoStore.shared.url(for: photo.fileName),
                to: photoFolder.appendingPathComponent(photo.fileName)
            )
        }
        let zipURL = root.appendingPathComponent(folder.lastPathComponent + ".zip")
        try zipDirectory(folder, to: zipURL)
        try? fileManager.removeItem(at: folder)
        return zipURL
    }

    /// Uses the system's built-in zipping of folders (NSFileCoordinator `.forUploading`).
    private static func zipDirectory(_ directory: URL, to target: URL) throws {
        var coordinatorError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: directory, options: .forUploading, error: &coordinatorError) { zipURL in
            do {
                try FileManager.default.copyItem(at: zipURL, to: target)
            } catch {
                copyError = error
            }
        }
        if let error = coordinatorError ?? copyError {
            throw error
        }
    }

    // MARK: Import

    /// Extracts the archive, copies photos into the store and returns the snapshot to merge.
    static func read(zipAt url: URL) throws -> DiarySnapshot {
        let entries = try ZipReader(url: url).entries()
        guard let diaryEntry = entries.first(where: { $0.path.hasSuffix("diary.json") }) else {
            throw ArchiveError.missingDiary
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let document = try decoder.decode(Document.self, from: try diaryEntry.data())
        guard document.schemaVersion <= schemaVersion else {
            throw ArchiveError.unsupportedVersion(document.schemaVersion)
        }

        let knownFileNameSet = Set(document.photos.map(\.fileName))
        for entry in entries where entry.path.contains("photos/") {
            let fileName = (entry.path as NSString).lastPathComponent
            // Only names listed in diary.json – never write arbitrary paths from the archive.
            guard knownFileNameSet.contains(fileName), !PhotoStore.shared.exists(fileName) else { continue }
            try entry.data().write(to: PhotoStore.shared.url(for: fileName), options: .atomic)
        }

        return DiarySnapshot(
            children: document.children.map {
                Child(
                    id: $0.id, name: $0.name, birthDateEpochDay: KotlinLong.from($0.birthDateEpochDay),
                    updatedAt: $0.updatedAt, deletedAt: KotlinLong.from($0.deletedAt), dueDateEpochDay: KotlinLong.from($0.dueDateEpochDay)
                )
            },
            entries: document.entries.map { dto in
                Entry(
                    id: dto.id,
                    childId: dto.childId,
                    type: [EntryType.photo, .measurement, .milestone, .note].first { $0.name == dto.type } ?? .milestone,
                    occurredAt: dto.occurredAt,
                    title: dto.title,
                    note: dto.note,
                    isMonthlyPhoto: dto.isMonthlyPhoto,
                    weightGrams: KotlinInt.from(dto.weightGrams),
                    heightMm: KotlinInt.from(dto.heightMm),
                    headCircumferenceMm: KotlinInt.from(dto.headCircumferenceMm),
                    updatedAt: dto.updatedAt,
                    deletedAt: KotlinLong.from(dto.deletedAt),
                    photos: [],
                    drawing: dto.drawing
                )
            },
            photos: document.photos.map {
                Photo(
                    id: $0.id, childId: $0.childId, ownerId: $0.ownerId, fileName: $0.fileName,
                    sortIndex: Int32($0.sortIndex), updatedAt: $0.updatedAt, deletedAt: KotlinLong.from($0.deletedAt),
                    latitude: KotlinDouble.from($0.latitude), longitude: KotlinDouble.from($0.longitude)
                )
            }
        )
    }
}
