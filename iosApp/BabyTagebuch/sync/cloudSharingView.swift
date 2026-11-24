import CloudKit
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

extension CKShare: @retroactive Identifiable {
    public var id: CKRecord.ID { recordID }
}
