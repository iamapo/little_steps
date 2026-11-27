import CloudKit
import CoreImage.CIFilterBuiltins
import Shared
import SwiftUI
import UIKit

/// Presents Apple's share management UI for the child's diary zone.
struct CloudSharingView: UIViewControllerRepresentable {
    let share: CKShare
    let container: CKContainer

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPrivate]
        controller.modalPresentationStyle = .formSheet
        return controller
    }

    func updateUIViewController(_ uiViewController: UICloudSharingController, context: Context) {}
}

/// Shows the public share link as a QR code; scanning it opens the App Store or, if installed, the diary.
struct ShareQrView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let image = Self.qrImage(for: url) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 280)
                        .accessibilityLabel("QR-Code zum Tagebuch")
                }
                Text("Scannen mit der iPhone-Kamera. Wer den Code scannt, kann das Tagebuch sehen und bearbeiten – teile ihn nur mit Personen, denen du vertraust.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                ShareLink(item: url) {
                    Label("Link senden", systemImage: "square.and.arrow.up")
                }
            }
            .padding()
            .navigationTitle("Per QR-Code teilen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        dismiss()
                    }
                }
            }
        }
    }

    private static func qrImage(for url: URL) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cgImage = CIContext().createCGImage(output, from: output.extent)
        else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

/// Resolves who created an entry or photo in a shared diary.
struct DiaryAuthors {
    struct Author: Equatable {
        /// "dir" for the current user, else the participant's short name.
        let name: String
        let initial: String
        let isMe: Bool
    }

    /// Creator ids that mean the current user (`__defaultOwner__` and the real user record name).
    let meSet: Set<String>
    /// Creator id → short display name from the share participants.
    let nameMap: [String: String]
    /// The current user's own short name, for the photo badge initial.
    let myName: String?
    /// Reads the persisted creator live, so rows pick up records that synced after loading.
    let creatorOf: (String) -> String?

    func author(recordName: String) -> Author {
        // No creator yet = created here and not uploaded yet.
        guard let creator = creatorOf(recordName), !meSet.contains(creator) else {
            return Author(name: String(localized: "dir"), initial: Self.initial(of: myName ?? String(localized: "Ich")), isMe: true)
        }
        let name = nameMap[creator] ?? String(localized: "Partner:in")
        return Author(name: name, initial: Self.initial(of: name), isMe: false)
    }

    private static func initial(of name: String) -> String {
        name.first.map { String($0).uppercased() } ?? "?"
    }

    func author(entryId: String) -> Author {
        author(recordName: "entry_\(entryId)")
    }

    func author(photoId: String) -> Author {
        author(recordName: "photo_\(photoId)")
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

extension CKShare: @retroactive Identifiable {
    public var id: CKRecord.ID { recordID }
}
