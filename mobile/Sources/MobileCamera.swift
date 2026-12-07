import Combine
import AVFoundation
import SwiftUI
import CoreImage
import ImageIO

@MainActor
final class MobileCamera: ObservableObject {
    @Published private(set) var filters = CameraFilters()
    @Published private(set) var selection = ""
    @Published private(set) var devices: [AVCaptureDevice] = []
    @Published private(set) var isPreviewing = false
    @Published private(set) var isCapturing = false
    @Published private(set) var frame: CGImage?
    var onCapture: ((URL) -> Void)?
    var onError: ((String) -> Void)?

    private let worker = CameraWorker()
    private var sessionID = UUID()

    func start() {
        guard !isPreviewing else { return }
        isPreviewing = true
        let id = UUID()
        sessionID = id
        Task {
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
            guard id == sessionID else { return }
            guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
                fail("Allow Camera access for Sombrero in Settings.")
                return
            }
            devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera],
                                                       mediaType: .video, position: .unspecified).devices
            guard let device = devices.first(where: { $0.uniqueID == selection })
                ?? devices.first(where: { $0.position == .front }) ?? devices.first else {
                fail("No camera is available.")
                return
            }
            selection = device.uniqueID
            open(device)
        }
    }

    func selectCamera(_ id: String) {
        guard id != selection, isPreviewing, !isCapturing,
              let device = devices.first(where: { $0.uniqueID == id }) else { return }
        selection = id
        open(device)
    }

    func stepColor(by offset: Int) {
        var updated = filters
        updated.color = stepped(updated.color, by: offset)
        setFilters(updated)
    }

    func stepDistortion(by offset: Int) {
        var updated = filters
        updated.distortion = stepped(updated.distortion, by: offset)
        setFilters(updated)
    }

    private func stepped<Filter: CaseIterable & Equatable>(_ selected: Filter, by offset: Int) -> Filter {
        let options = Array(Filter.allCases)
        guard let index = options.firstIndex(of: selected) else { return selected }
        return options[(index + offset + options.count) % options.count]
    }

    private func setFilters(_ updated: CameraFilters) {
        filters = updated
        worker.setFilters(updated)
    }

    func capture() {
        guard isPreviewing, frame != nil, !isCapturing else { return }
        isCapturing = true
        let id = sessionID
        worker.capture(filters: filters) { [weak self] result in
            Task { @MainActor in
                guard let self, self.sessionID == id else {
                    if case .success(let url) = result { try? FileManager.default.removeItem(at: url) }
                    return
                }
                self.stop()
                switch result {
                case .success(let url): self.onCapture?(url)
                case .failure(let error): self.onError?(error.localizedDescription)
                }
            }
        }
    }

    func stop() {
        sessionID = UUID()
        isPreviewing = false
        isCapturing = false
        frame = nil
        worker.stop()
    }

    private func open(_ device: AVCaptureDevice) {
        let id = UUID()
        sessionID = id
        frame = nil
        worker.start(device: device, filters: filters) { [weak self] result in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                switch result {
                case .success(let frame): self.frame = frame
                case .failure(let error): self.fail(error.localizedDescription)
                }
            }
        }
    }

    private func fail(_ message: String) {
        stop()
        onError?(message)
    }
}

private final class CameraWorker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    private let queue = DispatchQueue(label: "sombrero.mobile.camera", qos: .userInitiated)
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var session: AVCaptureSession?
    private var output: AVCapturePhotoOutput?
    private var preview: ((Result<CGImage, Error>) -> Void)?
    private var capture: (id: Int64, filters: CameraFilters, result: (Result<URL, Error>) -> Void)?
    private var filters = CameraFilters()
    private var face: CGRect?
    private var lastFrame = 0.0
    private var lastFace = 0.0

    func start(device: AVCaptureDevice, filters: CameraFilters, preview: @escaping (Result<CGImage, Error>) -> Void) {
        queue.async {
            self.close()
            self.filters = filters
            do {
                let session = AVCaptureSession()
                let photo = AVCapturePhotoOutput()
                let video = AVCaptureVideoDataOutput()
                video.alwaysDiscardsLateVideoFrames = true
                let input = try AVCaptureDeviceInput(device: device)
                session.sessionPreset = .photo
                guard session.canAddInput(input), session.canAddOutput(photo), session.canAddOutput(video) else {
                    throw CameraError.unavailable
                }
                session.addInput(input)
                session.addOutput(photo)
                session.addOutput(video)
                for output in [photo as AVCaptureOutput, video] {
                    guard let connection = output.connection(with: .video) else { continue }
                    if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                    if connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = device.position == .front
                    }
                }
                video.setSampleBufferDelegate(self, queue: self.queue)
                self.session = session
                self.output = photo
                self.preview = preview
                session.startRunning()
                guard session.isRunning else { throw CameraError.unavailable }
            } catch {
                self.close()
                preview(.failure(error))
            }
        }
    }

    func stop() { queue.async { self.close() } }

    private func close() {
        session?.stopRunning()
        session = nil
        output = nil
        preview = nil
        capture = nil
        face = nil
        lastFace = 0
        lastFrame = 0
    }

    func setFilters(_ updated: CameraFilters) {
        queue.async {
            if self.filters.distortion != updated.distortion {
                self.face = nil
                self.lastFace = 0
            }
            self.filters = updated
        }
    }

    func capture(filters: CameraFilters, completion: @escaping (Result<URL, Error>) -> Void) {
        queue.async {
            guard let output = self.output, self.session?.isRunning == true else {
                completion(.failure(CameraError.unavailable))
                return
            }
            let settings = AVCapturePhotoSettings()
            self.capture = (settings.uniqueID, filters, completion)
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFrame >= 1.0 / 18, let buffer = sampleBuffer.imageBuffer else { return }
        lastFrame = now
        let original = CIImage(cvPixelBuffer: buffer)
        let scale = min(1, 640 / max(original.extent.width, original.extent.height))
        let image = original.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        if filters.distortion.tracksFace, now - lastFace >= 0.14 {
            face = CameraDistortionFilter.detectFace(in: image)
            lastFace = now
        }
        let result = filters.apply(to: image, face: face)
        if let rendered = context.createCGImage(result, from: image.extent) { preview?(.success(rendered)) }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        queue.async {
            guard let capture = self.capture, capture.id == photo.resolvedSettings.uniqueID else { return }
            self.capture = nil
            do {
                if let error { throw error }
                guard let data = photo.fileDataRepresentation(),
                      let full = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                    throw CameraError.photo
                }
                let scale = min(1, 2400 / max(full.extent.width, full.extent.height))
                let image = full.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let face = capture.filters.distortion.tracksFace ? CameraDistortionFilter.detectFace(in: image) : nil
                let result = capture.filters.apply(to: image, face: face)
                guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let jpeg = self.context.jpegRepresentation(of: result, colorSpace: colorSpace,
                                                                 options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.9])
                else { throw CameraError.photo }
                let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("jpg")
                try jpeg.write(to: file, options: .atomic)
                capture.result(.success(file))
            } catch { capture.result(.failure(error)) }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard let error else { return }
        queue.async {
            guard let capture = self.capture, capture.id == resolvedSettings.uniqueID else { return }
            self.capture = nil
            capture.result(.failure(error))
        }
    }
}

private enum CameraError: LocalizedError {
    case unavailable, photo

    var errorDescription: String? {
        switch self {
        case .unavailable: "The camera could not start."
        case .photo: "Sombrero could not capture the photo."
        }
    }
}
