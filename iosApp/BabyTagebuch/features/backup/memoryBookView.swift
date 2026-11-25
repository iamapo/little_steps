import Shared
import SwiftUI
import UIKit

struct MemoryBookView: View {
    let child: Child
    @State private var holder: ViewModelHolder<BackupViewModel, BackupUiState>
    @State private var fromMonth: Int32 = 0
    @State private var toMonth: Int32 = 0
    @State private var pdfURL: URL?
    @State private var isWorking = false
    @State private var errorMessage: String?

    init(environment: AppEnvironment, child: Child) {
        self.child = child
        let viewModel = environment.container.backupViewModel(child: child, todayEpochDay: Date().epochDay)
        _holder = State(initialValue: ViewModelHolder(viewModel))
        _toMonth = State(initialValue: viewModel.currentState.currentLifeMonth)
    }

    var body: some View {
        let maxMonth = holder.state.currentLifeMonth
        Form {
            Section {
                Stepper(value: $fromMonth, in: 0...toMonth) {
                    LabeledContent("Von", value: Formatting.lifeMonth(fromMonth))
                }
                Stepper(value: $toMonth, in: fromMonth...max(maxMonth, fromMonth)) {
                    LabeledContent("Bis", value: Formatting.lifeMonth(toMonth))
                }
            } header: {
                Text("Zeitraum")
            } footer: {
                Text("Pro Lebensmonat eine Seite mit Monatsfoto, Messwerten und Entdeckungen.")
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

/// Draws the memory book as A4 PDF with UIKit text and image drawing.
enum MemoryBookRenderer {
    private static let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 48

    static func render(child: Child, pages: [MemoryBookPage]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Erinnerungsbuch-\(child.displayName).pdf")
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Erinnerungsbuch \(child.displayName)"]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        try renderer.writePDF(to: url) { context in
            drawCover(child: child, context: context)
            for page in pages {
                drawPage(page, child: child, context: context)
            }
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

    private static func drawPage(_ page: MemoryBookPage, child: Child, context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        let contentWidth = pageRect.width - 2 * margin
        var y = margin

        let heading = NSAttributedString(string: Formatting.lifeMonth(page.lifeMonth), attributes: [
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
        y += dateLine.size().height + 16

        if let photo = page.monthlyPhoto, let image = PhotoStore.shared.thumbnail(photo.fileName, maxPixelSize: 2000) {
            let maxHeight: CGFloat = 440
            let scale = min(contentWidth / image.size.width, maxHeight / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let rect = CGRect(x: margin + (contentWidth - size.width) / 2, y: y, width: size.width, height: size.height)
            UIBezierPath(roundedRect: rect, cornerRadius: 12).addClip()
            image.draw(in: rect)
            context.cgContext.resetClip()
            y += size.height + 20
        }

        let bodyAttributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.black]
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
            y += line.size().height + 16
        }

        if !page.milestones.isEmpty {
            let lines = page.milestones.map { milestone in
                let date = Date(epochMillis: milestone.occurredAt).formatted(date: .abbreviated, time: .omitted)
                let note = milestone.note.isEmpty ? "" : " – \(milestone.note)"
                return "• \(date): \(milestone.title)\(note)"
            }
            let text = NSAttributedString(string: lines.joined(separator: "\n"), attributes: bodyAttributes)
            let rect = CGRect(x: margin, y: y, width: contentWidth, height: pageRect.height - y - margin)
            text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        }
    }
}
