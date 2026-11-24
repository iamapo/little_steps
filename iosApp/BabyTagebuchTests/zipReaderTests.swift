import XCTest
@testable import BabyTagebuch

final class ZipReaderTests: XCTestCase {
    /// Round trip through the system zipper (deflate) that the export uses.
    func testReadsArchiveCreatedBySystemZipper() throws {
        let fileManager = FileManager.default
        let folder = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: folder.appendingPathComponent("photos"), withIntermediateDirectories: true)
        let json = Data(String(repeating: "{\"hallo\": \"welt\"}\n", count: 500).utf8)
        let binary = Data((0..<50_000).map { _ in UInt8.random(in: 0...255) })
        try json.write(to: folder.appendingPathComponent("diary.json"))
        try binary.write(to: folder.appendingPathComponent("photos/a.heic"))

        var zipData: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &error) { url in
            zipData = try? Data(contentsOf: url)
        }
        let archive = try XCTUnwrap(zipData)

        let entries = try ZipReader(data: archive).entries()
        let diary = try XCTUnwrap(entries.first { $0.path.hasSuffix("diary.json") })
        let photo = try XCTUnwrap(entries.first { $0.path.hasSuffix("photos/a.heic") })
        XCTAssertEqual(try diary.data(), json)
        XCTAssertEqual(try photo.data(), binary)
    }

    func testRejectsGarbage() {
        XCTAssertThrowsError(try ZipReader(data: Data(repeating: 7, count: 100)).entries())
    }

    func testEpochDayRoundTrip() {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 23))!
        XCTAssertEqual(Date(epochDay: date.epochDay), Calendar.current.startOfDay(for: date))
        XCTAssertEqual(Date(timeIntervalSince1970: 0).addingTimeInterval(12 * 3600).epochDay, 0)
    }
}
