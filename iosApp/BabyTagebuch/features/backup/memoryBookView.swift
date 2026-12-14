import PencilKit
import Shared
import SwiftUI
import UIKit

struct MemoryBookView: View {
    let child: Child
    @State private var holder: ViewModelHolder<BackupViewModel, BackupUiState>
    @State private var fromMonth: Int32
    @State private var toMonth: Int32 = 0
    @State private var pdfURL: URL?
    @State private var isWorking = false
    @State private var errorMessage: String?

    init(environment: AppEnvironment, child: Child) {
        self.child = child
        _fromMonth = State(initialValue: Self.firstMonth(of: child))
        let viewModel = environment.container.backupViewModel(child: child, todayEpochDay: Date().epochDay)
        _holder = State(initialValue: ViewModelHolder(viewModel))
        _toMonth = State(initialValue: viewModel.currentState.currentLifeMonth)
    }

    var body: some View {
        let maxMonth = holder.state.currentLifeMonth
        let minMonth = Self.firstMonth(of: child)
        Form {
            Section {
                Stepper(value: $fromMonth, in: minMonth...toMonth) {
                    LabeledContent("Von", value: Formatting.memoryBookSection(fromMonth))
                }
                Stepper(value: $toMonth, in: fromMonth...max(maxMonth, fromMonth)) {
                    LabeledContent("Bis", value: Formatting.memoryBookSection(toMonth))
                }
            } header: {
                Text("Zeitraum")
            } footer: {
                Text(FeatureFlags.shared.isEnabled(.pregnancyMemoryBook)
                    ? "A4 hochkant, pro Lebensmonat und Schwangerschafts-Trimester eine Doppelseite: Monatsfoto und Messwerte links, bis zu vier weitere Fotos, Entdeckungen und Notizen rechts."
                    : "A4 hochkant, pro Lebensmonat eine Doppelseite: Monatsfoto und Messwerte links, bis zu vier weitere Fotos, Entdeckungen und Notizen rechts.")
            }

            Section {
                Button {
                    Task { await render() }
                } label: {
                    Label("PDF erstellen", systemImage: "doc.richtext")
                }
                .disabled(isWorking)
                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("PDF teilen oder drucken", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .overlay {
            if isWorking {
                ProgressView().controlSize(.large)
            }
        }
        .appBackground()
        .navigationTitle("Erinnerungsbuch")
        .onChange(of: fromMonth) { pdfURL = nil }
        .onChange(of: toMonth) { pdfURL = nil }
        .alert("PDF", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// Trimester pages need the due date to place entries before birth.
    private static func firstMonth(of child: Child) -> Int32 {
        guard FeatureFlags.shared.isEnabled(.pregnancyMemoryBook), child.dueDateEpochDay != nil else {
            return 0
        }
        return MemoryBookPage.companion.FIRST_TRIMESTER
    }

    private func render() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let pages = try await holder.viewModel.memoryBook(fromLifeMonth: fromMonth, toLifeMonth: toMonth)
            let child = child
            pdfURL = try await Task.detached { try MemoryBookRenderer.render(child: child, pages: pages) }.value
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Draws the memory book as A4 portrait PDF with UIKit text and image drawing.
/// Page 1 is the cover (a right-hand page), so every month lands on a facing left/right pair.
enum MemoryBookRenderer {
    private static let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 48
    private static let gap: CGFloat = 12
    private static let contentWidth = pageRect.width - 2 * margin
    /// About 300 dpi across the A4 width, enough for print.
    private static let heroPixelSize = 2500
    private static let gridPixelSize = 1300

    static func render(child: Child, pages: [MemoryBookPage]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Erinnerungsbuch-\(child.displayName).pdf")
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Erinnerungsbuch \(child.displayName)"]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        try renderer.writePDF(to: url) { context in
            drawCover(child: child, context: context)
            for page in pages {
                drawLeftPage(page, context: context)
                drawRightPage(page, context: context)
            }
            // Cover plus two pages per month is odd; print services need an even page count.
            context.beginPage()
        }
        return url
    }

    private static func drawCover(child: Child, context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        let title = NSAttributedString(string: child.displayName, attributes: [
            .font: UIFont.systemFont(ofSize: 44, weight: .bold),
            .foregroundColor: UIColor.black,
        ])
        let subtitle = NSAttributedString(
            string: child.birthDay.map { String(localized: "geboren am \($0.formatted(date: .long, time: .omitted))") } ?? "",
            attributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.darkGray]
        )
        let titleSize = title.size()
        title.draw(at: CGPoint(x: (pageRect.width - titleSize.width) / 2, y: pageRect.midY - 40))
        let subtitleSize = subtitle.size()
        subtitle.draw(at: CGPoint(x: (pageRect.width - subtitleSize.width) / 2, y: pageRect.midY + 20))
    }

    /// Month heading, the monthly photo large and the latest measurement.
    private static func drawLeftPage(_ page: MemoryBookPage, context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        var y = margin

        let heading = NSAttributedString(string: Formatting.memoryBookSection(page.lifeMonth), attributes: [
            .font: UIFont.systemFont(ofSize: 28, weight: .bold),
            .foregroundColor: UIColor.black,
        ])
        heading.draw(at: CGPoint(x: margin, y: y))
        y += heading.size().height + 4

        let start = Date(epochDay: page.monthStartEpochDay)
        let dateLine = NSAttributedString(
            string: String(localized: "ab \(start.formatted(date: .long, time: .omitted))"),
            attributes: [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor.darkGray]
        )
        dateLine.draw(at: CGPoint(x: margin, y: y))
        y += dateLine.size().height + 20

        if let photo = heroPhoto(of: page), let image = PhotoStore.shared.thumbnail(photo.fileName, maxPixelSize: heroPixelSize) {
            let maxHeight: CGFloat = 560
            let scale = min(contentWidth / image.size.width, maxHeight / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let rect = CGRect(x: margin + (contentWidth - size.width) / 2, y: y, width: size.width, height: size.height)
            drawImage(image, filling: rect, context: context)
            y += size.height + 20
        }

        if let measurement = page.latestMeasurement {
            let values = [
                measurement.weightGrams.map { Formatting.weight(grams: $0.int32Value) },
                measurement.heightMm.map { Formatting.length(millimetres: $0.int32Value) },
                measurement.headCircumferenceMm.map { String(localized: "Kopf \(Formatting.length(millimetres: $0.int32Value))") },
            ].compactMap { $0 }.joined(separator: "  ·  ")
            let line = NSAttributedString(string: values, attributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold),
                .foregroundColor: UIColor.black,
            ])
            line.draw(at: CGPoint(x: margin, y: y))
        }
    }

    /// Grid of the further photos, then milestones, notes and handwriting below.
    private static func drawRightPage(_ page: MemoryBookPage, context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        var y = margin

        let gridImages = gridPhotos(of: page).compactMap { PhotoStore.shared.thumbnail($0.fileName, maxPixelSize: gridPixelSize) }
        if !gridImages.isEmpty {
            let columns: CGFloat = gridImages.count == 1 ? 1 : 2
            let cellWidth = (contentWidth - (columns - 1) * gap) / columns
            let cellHeight: CGFloat = gridImages.count == 1 ? 360 : cellWidth
            for (i, image) in gridImages.enumerated() {
                let column = CGFloat(i % Int(columns))
                let row = CGFloat(i / Int(columns))
                let rect = CGRect(
                    x: margin + column * (cellWidth + gap),
                    y: y + row * (cellHeight + gap),
                    width: cellWidth,
                    height: cellHeight
                )
                drawImage(image, filling: rect, context: context)
            }
            let rows = ceil(CGFloat(gridImages.count) / columns)
            y += rows * cellHeight + (rows - 1) * gap + 24
        }

        let bodyAttributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.black]
        let milestoneLines = page.milestones.map { milestone in
            let date = Date(epochMillis: milestone.occurredAt).formatted(date: .abbreviated, time: .omitted)
            let note = milestone.note.isEmpty ? "" : " – \(milestone.note)"
            return "★ \(date): \(milestone.title)\(note)"
        }
        let noteLines = page.notes.compactMap { note in
            let text = [note.title, note.note].filter { !$0.isEmpty }.joined(separator: ": ")
            return text.isEmpty ? nil : "„\(text)“"
        }
        let lines = milestoneLines + noteLines
        if !lines.isEmpty {
            let text = NSAttributedString(string: lines.joined(separator: "\n"), attributes: bodyAttributes)
            let rect = CGRect(x: margin, y: y, width: contentWidth, height: pageRect.height - y - margin)
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            y += ceil(text.boundingRect(with: rect.size, options: .usesLineFragmentOrigin, context: nil).height) + 20
        }

        for note in page.notes {
            let remaining = pageRect.height - margin - y
            guard remaining > 80, let image = handwritingImage(note.drawing) else { continue }
            let scale = min(contentWidth / image.size.width, remaining / image.size.height, 1)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: margin, y: y, width: size.width, height: size.height))
            y += size.height + gap
        }

        if y == margin {
            drawWritingLines(context: context)
        }
    }

    /// An otherwise empty right page becomes room to write in the printed book.
    private static func drawWritingLines(context: UIGraphicsPDFRendererContext) {
        let label = NSAttributedString(string: String(localized: "Platz für Erinnerungen"), attributes: [
            .font: UIFont.systemFont(ofSize: 13),
            .foregroundColor: UIColor.gray,
        ])
        label.draw(at: CGPoint(x: margin, y: margin))
        let lineSpacing: CGFloat = 32
        var lineY = margin + 60
        context.cgContext.setStrokeColor(UIColor(white: 0.85, alpha: 1).cgColor)
        context.cgContext.setLineWidth(0.5)
        while lineY < pageRect.height - margin {
            context.cgContext.move(to: CGPoint(x: margin, y: lineY))
            context.cgContext.addLine(to: CGPoint(x: pageRect.width - margin, y: lineY))
            lineY += lineSpacing
        }
        context.cgContext.strokePath()
    }

    /// Without a photo entry in the month, the first further photo moves up to the left page.
    private static func heroPhoto(of page: MemoryBookPage) -> Photo? {
        page.monthlyPhoto ?? page.photos.first
    }

    private static func gridPhotos(of page: MemoryBookPage) -> [Photo] {
        page.monthlyPhoto == nil ? Array(page.photos.dropFirst()) : page.photos
    }

    /// Aspect fill, cropped to rounded corners.
    private static func drawImage(
        _ image: UIImage,
        filling rect: CGRect,
        context: UIGraphicsPDFRendererContext
    ) {
        let scale = max(rect.width / image.size.width, rect.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let drawRect = CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
        context.cgContext.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 8).addClip()
        image.draw(in: drawRect)
        context.cgContext.restoreGState()
    }

    /// Dark ink on paper regardless of the app's appearance.
    private static func handwritingImage(_ base64: String?) -> UIImage? {
        guard let drawing = HandwrittenNote.drawing(from: base64), !drawing.strokes.isEmpty else { return nil }
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = drawing.image(from: drawing.bounds.insetBy(dx: -8, dy: -8), scale: 3)
        }
        return image
    }
}
