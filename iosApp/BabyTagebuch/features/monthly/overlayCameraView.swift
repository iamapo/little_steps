@preconcurrency import AVFoundation
import CoreLocation
import SwiftUI

/// Full-screen camera. With an overlay file the last monthly photo is shown semi-transparently for the same pose.
/// Calls `onFinish` with the stored file name, or nil when cancelled.
struct OverlayCameraView: View {
    let overlayFileName: String?
    let onFinish: (String?) -> Void
    @State private var camera = CameraModel()
    @State private var overlayOpacity = 0.35
    @State private var overlayImage: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if camera.isAvailable {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                    .overlay {
                        if let overlayImage {
                            Image(uiImage: overlayImage)
                                .resizable()
                                .scaledToFill()
                                .opacity(overlayOpacity)
                                .allowsHitTesting(false)
                                .ignoresSafeArea()
                        }
                    }
            } else {
                ContentUnavailableView(
                    "Kamera nicht verfügbar",
                    systemImage: "camera.badge.ellipsis",
                    description: Text("Erlaube den Kamerazugriff in den Einstellungen.")
                )
                .foregroundStyle(.white)
            }
            controls
        }
        .statusBarHidden()
        .task {
            await camera.start()
            if let overlayFileName {
                overlayImage = PhotoStore.shared.image(overlayFileName)
            }
        }
        .onDisappear { camera.stop() }
    }

    private var controls: some View {
        VStack {
            HStack {
                Button("Abbrechen") { onFinish(nil) }
                    .foregroundStyle(.white)
                Spacer()
                if camera.isAvailable {
                    Button {
                        camera.switchCamera()
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath.camera")
                            .font(.title2)
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("Kamera wechseln")
                }
            }
            .padding()
            .background(.black.opacity(0.3))

            Spacer()

            VStack(spacing: 16) {
                if overlayImage != nil {
                    HStack {
                        Image(systemName: "circle.lefthalf.filled")
                            .foregroundStyle(.white)
                        Slider(value: $overlayOpacity, in: 0...0.8)
                            .accessibilityLabel("Deckkraft des letzten Monatsfotos")
                    }
                    .padding(.horizontal, 32)
                }
                Button {
                    Task {
                        if let data = await camera.capture(), let fileName = try? PhotoStore.shared.save(data: data) {
                            onFinish(fileName)
                        }
                    }
                } label: {
                    Circle()
                        .strokeBorder(.white, lineWidth: 4)
                        .frame(width: 76, height: 76)
                        .overlay(Circle().fill(.white).padding(8))
                }
                .disabled(!camera.isAvailable || camera.isCapturing)
                .accessibilityLabel("Foto aufnehmen")
            }
            .padding(.bottom, 24)
        }
    }
}

@MainActor
@Observable
final class CameraModel: NSObject {
    let session = AVCaptureSession()
    private(set) var isAvailable = false
    private(set) var isCapturing = false
    private let output = AVCapturePhotoOutput()
    private var position: AVCaptureDevice.Position = .back
    private var continuation: CheckedContinuation<Data?, Never>?
    private let sessionQueue = DispatchQueue(label: "camera.session")
    // Only the latest fix is read at capture time, so no delegate is needed.
    private let locationManager = CLLocationManager()

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            return
        }
        guard configure(position: position) else {
            return
        }
        isAvailable = true
        let session = session
        sessionQueue.async { session.startRunning() }
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }

    func stop() {
        let session = session
        sessionQueue.async { session.stopRunning() }
        locationManager.stopUpdatingLocation()
    }

    func switchCamera() {
        position = position == .back ? .front : .back
        _ = configure(position: position)
    }

    private func configure(position: AVCaptureDevice.Position) -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device)
        else {
            return false
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach { session.removeInput($0) }
        if session.canAddInput(input) {
            session.addInput(input)
        }
        if !session.outputs.contains(output), session.canAddOutput(output) {
            session.addOutput(output)
            output.maxPhotoQualityPrioritization = .quality
        }
        session.commitConfiguration()
        return true
    }

    func capture() async -> Data? {
        guard !isCapturing else { return nil }
        isCapturing = true
        defer { isCapturing = false }
        let settings = output.availablePhotoCodecTypes.contains(.hevc)
            ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            : AVCapturePhotoSettings()
        let data = await withCheckedContinuation { continuation in
            self.continuation = continuation
            output.capturePhoto(with: settings, delegate: self)
        }
        guard let data, let location = locationManager.location else {
            return data
        }
        return PhotoStore.addingLocation(location, to: data)
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in
            continuation?.resume(returning: data)
            continuation = nil
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // layerClass guarantees the type.
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
