import CoreLocation
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import BabyTagebuch

final class PhotoCaptureDateTests: XCTestCase {
    func testReadsCaptureDateWithOffset() throws {
        let data = try jpeg(exif: [
            kCGImagePropertyExifDateTimeOriginal: "2025:05:03 20:30:44",
            kCGImagePropertyExifOffsetTimeOriginal: "+02:00",
        ])
        let date = try XCTUnwrap(PhotoStore.captureDate(of: data))
        XCTAssertEqual(date, ISO8601DateFormatter().date(from: "2025-05-03T18:30:44Z"))
    }

    func testReturnsNilWithoutExif() throws {
        XCTAssertNil(PhotoStore.captureDate(of: try jpeg(exif: nil)))
    }

    func testLocationRoundTripKeepsHemisphereAndCaptureDate() throws {
        let original = try jpeg(exif: [kCGImagePropertyExifDateTimeOriginal: "2025:05:03 20:30:44"])
        XCTAssertNil(PhotoStore.location(of: original))
        let tagged = PhotoStore.addingLocation(CLLocation(latitude: -33.8568, longitude: -151.2153), to: original)
        let coordinate = try XCTUnwrap(PhotoStore.location(of: tagged))
        XCTAssertEqual(coordinate.latitude, -33.8568, accuracy: 0.0001)
        XCTAssertEqual(coordinate.longitude, -151.2153, accuracy: 0.0001)
        XCTAssertEqual(PhotoStore.captureDate(of: tagged), PhotoStore.captureDate(of: original))
    }

    private func jpeg(exif: [CFString: Any]?) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ))
        let properties = exif.map { [kCGImagePropertyExifDictionary: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, cgImage, properties)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
