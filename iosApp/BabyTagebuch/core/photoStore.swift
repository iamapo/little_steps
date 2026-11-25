import CoreLocation
import ImageIO
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Original photo files in Application Support plus a thumbnail cache. Kotlin only stores file names.
final class PhotoStore: @unchecked Sendable {
    static let shared = PhotoStore()

    let directory: URL
    private let thumbnailCache = NSCache<NSString, UIImage>()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = base.appendingPathComponent("Photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Photos are synced via iCloud, no need to duplicate them in device backups.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableDirectory = directory
        try? mutableDirectory.setResourceValues(values)
    }

    func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    func exists(_ fileName: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: fileName).path)
    }

    /// Stores the original bytes unchanged (HEIC from camera, original format from the library).
    func save(data: Data) throws -> String {
        let fileName = UUID().uuidString + "." + fileExtension(for: data)
        try data.write(to: url(for: fileName), options: .atomic)
        return fileName
    }

    /// Copies a file (e.g. a CKAsset or import) into the store under the given name.
    func importFile(at source: URL, as fileName: String) throws {
        let target = url(for: fileName)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.copyItem(at: source, to: target)
    }

    func delete(_ fileNames: [String]) {
        for fileName in fileNames {
            try? FileManager.default.removeItem(at: url(for: fileName))
            thumbnailCache.removeObject(forKey: fileName as NSString)
        }
    }

    /// Removes every stored photo (fresh start).
    func deleteAll() {
        let fileNames = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        delete(fileNames)
        thumbnailCache.removeAllObjects()
    }

    func image(_ fileName: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: fileName).path)
    }

    /// Downsampled image, decoded off the main thread by the caller.
    func thumbnail(_ fileName: String, maxPixelSize: Int = 600) -> UIImage? {
        let key = "\(fileName)#\(maxPixelSize)" as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        guard let source = CGImageSourceCreateWithURL(url(for: fileName) as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        thumbnailCache.setObject(image, forKey: key)
        return image
    }

    /// Asks once for library access; true if at least limited access is granted.
    static func requestLibraryAccess() async -> Bool {
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        return status == .authorized || status == .limited
    }

    /// Capture location of a library asset; nil without access or when the photo has none.
    static func libraryLocation(of itemIdentifier: String?) -> CLLocation? {
        guard let itemIdentifier else {
            return nil
        }
        return PHAsset.fetchAssets(withLocalIdentifiers: [itemIdentifier], options: nil).firstObject?.location
    }

    /// Writes the location into the GPS metadata without re-encoding the image; returns the input on failure.
    static func addingLocation(_ location: CLLocation, to data: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source)
        else {
            return data
        }
        let coordinate = location.coordinate
        let gps: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: abs(coordinate.latitude),
            kCGImagePropertyGPSLatitudeRef: coordinate.latitude >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude: abs(coordinate.longitude),
            kCGImagePropertyGPSLongitudeRef: coordinate.longitude >= 0 ? "E" : "W",
            kCGImagePropertyGPSHPositioningError: location.horizontalAccuracy,
        ]
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else {
            return data
        }
        let options = [kCGImageDestinationMetadata: gpsMetadata(gps, base: source)] as CFDictionary
        guard CGImageDestinationCopyImageSource(destination, source, options, nil) else {
            return data
        }
        return output as Data
    }

    /// Capture location from the file's GPS metadata, nil if it has none.
    static func location(of data: Data) -> CLLocationCoordinate2D? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
              let longitude = gps[kCGImagePropertyGPSLongitude] as? Double
        else {
            return nil
        }
        let latitudeSign: Double = gps[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -1 : 1
        let longitudeSign: Double = gps[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -1 : 1
        return CLLocationCoordinate2D(latitude: latitude * latitudeSign, longitude: longitude * longitudeSign)
    }

    private static func gpsMetadata(_ gps: [CFString: Any], base source: CGImageSource) -> CGImageMetadata {
        let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil).flatMap { CGImageMetadataCreateMutableCopy($0) }
            ?? CGImageMetadataCreateMutable()
        for (key, value) in gps {
            _ = CGImageMetadataSetValueMatchingImageProperty(
                metadata,
                kCGImagePropertyGPSDictionary,
                key,
                value as CFTypeRef
            )
        }
        return metadata
    }

    /// Capture time from EXIF (DateTimeOriginal + OffsetTimeOriginal), nil if the file has none.
    static func captureDate(of data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let dateTime = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // Without an offset the camera's local time is the best guess for the device's time zone.
        if let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String {
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ssxxx"
            return formatter.date(from: dateTime + offset)
        }
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: dateTime)
    }

    private func fileExtension(for data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              let type = UTType(typeIdentifier),
              let ext = type.preferredFilenameExtension
        else {
            return "jpg"
        }
        return ext
    }
}

/// Thumbnail view that loads asynchronously and re-checks when a synced file arrives.
struct PhotoThumbnail: View {
    let fileName: String
    var maxPixelSize: Int = 600
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .task(id: fileName) {
            let name = fileName
            let size = maxPixelSize
            image = await Task.detached(priority: .userInitiated) {
                PhotoStore.shared.thumbnail(name, maxPixelSize: size)
            }.value
        }
        .onReceive(NotificationCenter.default.publisher(for: .photoFileArrived)) { notification in
            guard image == nil, notification.object as? String == fileName else {
                return
            }
            image = PhotoStore.shared.thumbnail(fileName, maxPixelSize: maxPixelSize)
        }
        .accessibilityHidden(true)
    }
}

extension Notification.Name {
    /// Posted with the file name as object when a synced photo file was written.
    static let photoFileArrived = Notification.Name("photoFileArrived")
}
