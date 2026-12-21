import AVFoundation
import PolariCore
import UIKit

final class CameraController: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let queue = DispatchQueue(label: "polari.camera")
    private var latestBuffer: CVPixelBuffer?
    private(set) var usesSimulatorFallback = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    self?.configure()
                } else {
                    self?.usesSimulatorFallback = true
                }
            }
        default:
            usesSimulatorFallback = AVCaptureDevice.default(for: .video) == nil
            if !usesSimulatorFallback {
                configure()
            }
        }
        if AVCaptureDevice.default(for: .video) == nil {
            usesSimulatorFallback = true
        }
#if targetEnvironment(simulator)
        usesSimulatorFallback = true
#endif
    }

    func latestJPEG() -> Data? {
        queue.sync {
            guard let latestBuffer else { return nil }
            return ImageCodec.jpegData(from: latestBuffer)
        }
    }

    func latestGrayscale() -> GrayscaleImage? {
        queue.sync {
            guard let latestBuffer else { return nil }
            return ImageCodec.grayscale(from: latestBuffer)
        }
    }

    func latestPreviewImage() -> UIImage? {
        guard let data = latestJPEG() else { return nil }
        return UIImage(data: data)
    }

    private func configure() {
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .high
            guard
                let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(for: .video),
                let input = try? AVCaptureDeviceInput(device: device),
                self.session.canAddInput(input)
            else {
                self.usesSimulatorFallback = true
                self.session.commitConfiguration()
                return
            }
            self.session.addInput(input)
            self.output.alwaysDiscardsLateVideoFrames = true
            self.output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            self.output.setSampleBufferDelegate(self, queue: self.queue)
            if self.session.canAddOutput(self.output) {
                self.session.addOutput(self.output)
            }
            self.session.commitConfiguration()
            self.session.startRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        latestBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
    }
}
