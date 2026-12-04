import PencilKit
import SwiftUI

/// Handwritten note of an entry: PencilKit drawing stored as Base64 text, so sync and backup treat it like the note.
enum HandwrittenNote {
    /// Stays well below CloudKit's 1 MB limit for a record's non-asset fields.
    static let maxLength = 700_000

    static func drawing(from base64: String?) -> PKDrawing? {
        guard let base64, let data = Data(base64Encoded: base64) else { return nil }
        return try? PKDrawing(data: data)
    }

    /// Nil for an empty drawing, so clearing all strokes removes the note.
    static func encode(_ drawing: PKDrawing) -> String? {
        drawing.strokes.isEmpty ? nil : drawing.dataRepresentation().base64EncodedString()
    }
}

/// Renders the stored drawing as an image in the current light/dark appearance.
struct HandwrittenNoteImage: View {
    let base64: String
    @State private var image: UIImage?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // ZStack, not Group: modifiers on an empty Group never run, so the task would not start.
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
        }
        .accessibilityLabel("Handschriftliche Notiz")
        .task(id: "\(base64.hashValue)-\(colorScheme)") {
            guard let drawing = HandwrittenNote.drawing(from: base64) else { return }
            let style: UIUserInterfaceStyle = colorScheme == .dark ? .dark : .light
            var rendered: UIImage?
            // PencilKit adapts ink colours to the current trait collection while rendering.
            UITraitCollection(userInterfaceStyle: style).performAsCurrent {
                rendered = drawing.image(from: drawing.bounds.insetBy(dx: -8, dy: -8), scale: displayScale)
            }
            image = rendered
        }
    }
}

/// Full-screen canvas with the system tool picker; Apple Pencil and finger both draw.
struct HandwritingCanvasView: View {
    let initialBase64: String?
    let onDone: (String?) -> Void
    @State private var drawing = PKDrawing()
    @State private var isTooLarge = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CanvasRepresentable(drawing: $drawing)
                .background(Color.cardBackground)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Handschriftliche Notiz")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fertig", action: finish)
                    }
                }
                .alert("Die Notiz ist zu groß", isPresented: $isTooLarge) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("Bitte entferne einige Striche, damit sie synchronisiert werden kann.")
                }
        }
        .onAppear {
            drawing = HandwrittenNote.drawing(from: initialBase64) ?? PKDrawing()
        }
    }

    private func finish() {
        let encoded = HandwrittenNote.encode(drawing)
        guard (encoded?.count ?? 0) <= HandwrittenNote.maxLength else {
            isTooLarge = true
            return
        }
        onDone(encoded)
        dismiss()
    }
}

private struct CanvasRepresentable: UIViewRepresentable {
    @Binding var drawing: PKDrawing

    func makeCoordinator() -> Coordinator {
        Coordinator(drawing: $drawing)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawing = drawing
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        // The canvas never scrolls, so fingers can draw too (iPads without a Pencil).
        canvas.drawingPolicy = .anyInput
        canvas.delegate = context.coordinator
        let toolPicker = context.coordinator.toolPicker
        toolPicker.addObserver(canvas)
        toolPicker.setVisible(true, forFirstResponder: canvas)
        // The canvas must be in a window before it can take first responder and show the picker.
        DispatchQueue.main.async {
            canvas.becomeFirstResponder()
        }
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        if canvas.drawing != drawing {
            canvas.drawing = drawing
        }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let toolPicker = PKToolPicker()
        private let drawing: Binding<PKDrawing>

        init(drawing: Binding<PKDrawing>) {
            self.drawing = drawing
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            drawing.wrappedValue = canvasView.drawing
        }
    }
}
