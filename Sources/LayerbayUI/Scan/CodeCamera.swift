#if os(iOS)
    @preconcurrency import AVFoundation
    import BambuddyCore
    import SwiftUI
    import UIKit

    /// The picture of the camera. It reads each QR code in view.
    struct CodeCamera: UIViewRepresentable {
        let onCode: @MainActor (String) -> Void
        let onProblem: @MainActor (ScanProblem) -> Void

        func makeUIView(context _: Context) -> CodeCameraView {
            let view = CodeCameraView()
            view.onCode = onCode
            view.onProblem = onProblem
            view.start()
            return view
        }

        func updateUIView(_ view: CodeCameraView, context _: Context) {
            view.onCode = onCode
        }

        static func dismantleUIView(_ view: CodeCameraView, coordinator _: ()) {
            view.stop()
        }
    }

    final class CodeCameraView: UIView, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
        var onCode: @MainActor (String) -> Void = { _ in }
        var onProblem: @MainActor (ScanProblem) -> Void = { _ in }

        private let capture = AVCaptureSession()
        /// A start of the camera blocks its thread for some hundred milliseconds.
        private let queue = DispatchQueue(label: "camera")
        private var rotation: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?
        private var isStopped = false

        override static var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        private var preview: AVCaptureVideoPreviewLayer? {
            layer as? AVCaptureVideoPreviewLayer
        }

        func start() {
            Task {
                guard AVCaptureDevice.default(for: .video) != nil else { return onProblem(.noCamera) }
                guard await AVCaptureDevice.requestAccess(for: .video) else { return onProblem(.noPermission) }
                // The person can leave while the question of the system is open.
                if !isStopped {
                    connect()
                }
            }
        }

        func stop() {
            isStopped = true
            observation = nil
            queue.async { [capture] in capture.stopRunning() }
        }

        private func connect() {
            guard let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera), capture.canAddInput(input)
            else { return onProblem(.noCamera) }
            capture.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard capture.canAddOutput(output) else { return onProblem(.noCamera) }
            capture.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            preview?.session = capture
            preview?.videoGravity = .resizeAspectFill
            follow(camera)
            queue.async { [capture] in capture.startRunning() }
        }

        /// The picture stays upright on an iPad and on an iPhone in landscape.
        private func follow(_ camera: AVCaptureDevice) {
            let rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: preview)
            self.rotation = rotation
            observation = rotation.observe(
                \.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new],
            ) { [weak self] rotation, _ in
                let angle = rotation.videoRotationAngleForHorizonLevelPreview
                Task { @MainActor in
                    guard let connection = self?.preview?.connection,
                          connection.isVideoRotationAngleSupported(angle) else { return }
                    connection.videoRotationAngle = angle
                }
            }
        }

        func metadataOutput(
            _: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from _: AVCaptureConnection,
        ) {
            let codes = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
            if let code = codes.first {
                onCode(code)
            }
        }
    }
#endif
