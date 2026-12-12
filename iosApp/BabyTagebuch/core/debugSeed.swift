#if DEBUG
import PencilKit
import Shared
import UIKit

/// `-seedDemoData` fills an empty diary with sample entries for simulator checks.
enum DebugSeed {
    @MainActor
    static func runIfRequested(environment: AppEnvironment, state: AppUiState) {
        guard ProcessInfo.processInfo.arguments.contains("-seedDemoData"), !state.isLoading else { return }
        // Seed once per install, so a reset in the app really ends at onboarding.
        guard !UserDefaults.standard.bool(forKey: "didSeed") else { return }
        let container = environment.container
        guard let child = state.child else {
            let birth = Calendar.current.date(byAdding: .month, value: -4, to: Date()) ?? Date()
            let editor = container.childEditorViewModel(existing: nil, todayEpochDay: birth.epochDay)
            editor.setName(name: "Mia")
            editor.save()
            return
        }
        UserDefaults.standard.set(true, forKey: "didSeed")
        let colors: [UIColor] = [.systemPink, .systemOrange, .systemTeal, .systemIndigo]
        // Bremen, Bremen, Oldenburg, Norddeich: fills the places tab.
        let coordinates = [(53.0793, 8.8017), (53.0795, 8.8019), (53.1435, 8.2146), (53.6250, 7.1590)]
        for month in 0..<4 {
            let date = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.date(byAdding: .month, value: month, to: child.birthDay ?? Date()) ?? Date()) ?? Date()
            let photo = container.entryEditorViewModel(childId: child.id, entryId: nil, type: .photo)
            photo.setOccurredAt(millis: date.epochMillis)
            photo.setMonthlyPhoto(isMonthlyPhoto: true)
            if let fileName = sampleImage(color: colors[month], label: "\(month + 1)") {
                photo.addPhoto(fileName: fileName, latitude: KotlinDouble(double: coordinates[month].0), longitude: KotlinDouble(double: coordinates[month].1))
            }
            photo.save()
            let measurement = container.entryEditorViewModel(childId: child.id, entryId: nil, type: .measurement)
            measurement.setOccurredAt(millis: date.epochMillis + 3_600_000)
            measurement.setWeightGrams(grams: KotlinInt(int: Int32(3400 + month * 850)))
            measurement.setHeightMm(millimetres: KotlinInt(int: Int32(510 + month * 35)))
            measurement.save()
        }
        let milestone = container.entryEditorViewModel(childId: child.id, entryId: nil, type: .milestone)
        milestone.setTitle(title: "Erstes Lächeln")
        milestone.setNote(note: "Beim Wickeln am Morgen, ganz bewusst!")
        milestone.setOccurredAt(millis: (Calendar.current.date(byAdding: .day, value: 40, to: child.birthDay ?? Date()) ?? Date()).epochMillis)
        milestone.save()
        seedMemoryBookExtras(container: container, child: child)
    }

    /// Extra photos and a handwritten note in the second month, so the memory book grid has content.
    private static func seedMemoryBookExtras(container: AppContainer, child: Child) {
        let monthStart = Calendar.current.date(byAdding: .month, value: 1, to: child.birthDay ?? Date()) ?? Date()
        let colors: [UIColor] = [.systemGreen, .systemBlue, .systemPurple, .systemYellow, .systemRed, .systemMint]
        for (i, color) in colors.enumerated() {
            let photo = container.entryEditorViewModel(childId: child.id, entryId: nil, type: .photo)
            photo.setOccurredAt(millis: (Calendar.current.date(byAdding: .day, value: 4 + i * 4, to: monthStart) ?? monthStart).epochMillis)
            if let fileName = sampleImage(color: color, label: "\(i + 1)") {
                photo.addPhoto(fileName: fileName, latitude: nil, longitude: nil)
            }
            photo.save()
        }
        let note = container.entryEditorViewModel(childId: child.id, entryId: nil, type: .note)
        note.setOccurredAt(millis: (Calendar.current.date(byAdding: .day, value: 10, to: monthStart) ?? monthStart).epochMillis)
        note.setTitle(title: "Oma zu Besuch")
        note.setNote(note: "Sie hat das erste Mal auf Omas Arm geschlafen.")
        let points = (0..<40).map { k in
            PKStrokePoint(location: CGPoint(x: Double(k) * 8, y: 40 + sin(Double(k) / 3) * 25), timeOffset: Double(k) * 0.02, size: CGSize(width: 4, height: 4), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date()))
        note.setDrawing(drawing: HandwrittenNote.encode(PKDrawing(strokes: [stroke])))
        note.save()
    }

    private static func sampleImage(color: UIColor, label: String) -> String? {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
            let text = NSAttributedString(string: label, attributes: [.font: UIFont.systemFont(ofSize: 400, weight: .bold), .foregroundColor: UIColor.white])
            text.draw(at: CGPoint(x: 330, y: 360))
        }
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        return try? PhotoStore.shared.save(data: data)
    }
}
#endif
