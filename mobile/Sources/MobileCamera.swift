import Combine
import AVFoundation
import SwiftUI
import CoreImage
import ImageIO
import UniformTypeIdentifiers

@MainActor
final class MobileCamera: ObservableObject {
    @Published private(set) var filters = CameraFilters()
    struct Lens: Identifiable {
        let factor: CGFloat
        let displayFactor: CGFloat

        var id: CGFloat { factor }
        var title: String { Double(displayFactor).formatted(.number.precision(.fractionLength(0...1))) + "×" }
    }

    @Published private(set) var lensOptions: [Lens] = []
    @Published private(set) var selectedLens: CGFloat?
    @Published private(set) var canFlip = false
    @Published private(set) var isPreviewing = false
    @Published private(set) var isCapturing = false
    @Published private(set) var frame: CGImage?
    var onCapture: ((URL, CameraFilters) -> Void)?
    var onError: ((String) -> Void)?

    private let worker = CameraWorker()
    private var cameras: [AVCaptureDevice] = []
    private var selectedCamera: AVCaptureDevice?
    private var preferredZoom: [String: CGFloat] = [:]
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
            let types: [AVCaptureDevice.DeviceType] = [
                .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera
            ]
            let discovered = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video,
                                                               position: .unspecified).devices
            cameras = [AVCaptureDevice.Position.front, .back].compactMap { position in
                types.lazy.compactMap { type in
                    discovered.first { $0.position == position && $0.deviceType == type }
                }.first
            }
            canFlip = cameras.count > 1
            guard let device = cameras.first(where: { $0.position == selectedCamera?.position }) ?? cameras.first else {
                fail("No camera is available.")
                return
            }
            open(device)
        }
    }

    func flipCamera() {
        guard isPreviewing, !isCapturing, let selectedCamera,
              let otherCamera = cameras.first(where: { $0.position != selectedCamera.position }) else { return }
        open(otherCamera)
    }

    func selectLens(_ lens: Lens) {
        guard isPreviewing, !isCapturing, let device = selectedCamera,
              lensOptions.contains(where: { $0.id == lens.id }), selectedLens != lens.id else { return }
        let previous = selectedLens
        let id = sessionID
        selectedLens = lens.id
        preferredZoom[device.uniqueID] = lens.factor
        worker.setZoom(lens.factor, device: device) { [weak self] error in
            Task { @MainActor in
                guard let self, self.sessionID == id, self.selectedLens == lens.id else { return }
                self.selectedLens = previous
                self.preferredZoom[device.uniqueID] = previous
                self.onError?(error.localizedDescription)
            }
        }
    }

    func stepFilter<Filter: CaseIterable & Equatable>(_ keyPath: WritableKeyPath<CameraFilters, Filter>, by offset: Int) {
        var updated = filters
        updated.step(keyPath, by: offset)
        filters = updated
        worker.setFilters(updated)
    }

    func capture() {
        guard isPreviewing, frame != nil, !isCapturing else { return }
        isCapturing = true
        let id = sessionID
        let capturedFilters = filters
        worker.capture { [weak self] result in
            Task { @MainActor in
                guard let self, self.sessionID == id else {
                    if case .success(let url) = result { try? FileManager.default.removeItem(at: url) }
                    return
                }
                self.stop()
                switch result {
                case .success(let url): self.onCapture?(url, capturedFilters)
                case .failure(let error): self.onError?(error.localizedDescription)
                }
            }
        }
    }

    func stop() {
        sessionID = UUID()
        isPreviewing = false
        isCapturing = false
        lensOptions = []
        selectedLens = nil
        frame = nil
        worker.stop()
    }

    private func open(_ device: AVCaptureDevice) {
        let id = UUID()
        sessionID = id
        selectedCamera = device
        lensOptions = []
        selectedLens = nil
        frame = nil
        worker.start(device: device, filters: filters, preferredZoom: preferredZoom[device.uniqueID],
                     configured: { [weak self] options, selected in
            Task { @MainActor in
                guard let self, self.sessionID == id else { return }
                self.lensOptions = options
                self.selectedLens = selected
            }
        }) { [weak self] result in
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
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var preview: ((Result<CGImage, Error>) -> Void)?
    private var capture: (id: Int64, result: (Result<URL, Error>) -> Void)?
    private var filters = CameraFilters()
    private var face: CGRect?
    private var lastFrame = 0.0
    private var lastFace = 0.0

    func start(device: AVCaptureDevice, filters: CameraFilters, preferredZoom: CGFloat?,
               configured: @escaping ([MobileCamera.Lens], CGFloat) -> Void,
               preview: @escaping (Result<CGImage, Error>) -> Void) {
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
                    if connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = device.position == .front
                    }
                }
                video.setSampleBufferDelegate(self, queue: self.queue)
                self.session = session
                self.output = photo
                self.preview = preview
                self.configureRotation(for: device, in: session)
                session.startRunning()
                guard session.isRunning else { throw CameraError.unavailable }
                let lenses = Self.lenses(for: device)
                let selected = lenses.first { $0.factor == preferredZoom }
                    ?? lenses.min(by: { abs($0.displayFactor - 1) < abs($1.displayFactor - 1) })
                if let selected {
                    try Self.applyZoom(selected.factor, to: device)
                    configured(lenses, selected.factor)
                }
            } catch {
                self.close()
                preview(.failure(error))
            }
        }
    }

    func stop() { queue.async { self.close() } }

    private func configureRotation(for device: AVCaptureDevice, in session: AVCaptureSession) {
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        self.rotationCoordinator = coordinator
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) {
            Self.applyRotation(coordinator.videoRotationAngleRelative(toDeviceOrientation: .portrait), to: session)
            return
        }
        #endif
        // Use the capture angle for both outputs so the filtered preview and still agree.
        // A coordinator without a preview layer reports zero for its preview angle.
        Self.applyRotation(coordinator.videoRotationAngleForHorizonLevelCapture, to: session)
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) {
            [weak self, weak session] coordinator, _ in
            guard let self, let session else { return }
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            self.queue.async {
                guard self.session === session else { return }
                Self.applyRotation(angle, to: session)
            }
        }
    }

    private static func applyRotation(_ angle: CGFloat, to session: AVCaptureSession) {
        for output in session.outputs {
            guard let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle),
                  connection.videoRotationAngle != angle else { continue }
            connection.videoRotationAngle = angle
        }
    }

    func setZoom(_ factor: CGFloat, device: AVCaptureDevice, onError: @escaping (Error) -> Void) {
        queue.async {
            guard let input = self.session?.inputs.first as? AVCaptureDeviceInput, input.device.uniqueID == device.uniqueID else {
                return
            }
            do { try Self.applyZoom(factor, to: device) }
            catch { onError(error) }
        }
    }

    private static func applyZoom(_ factor: CGFloat, to device: AVCaptureDevice) throws {
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        device.videoZoomFactor = min(device.maxAvailableVideoZoomFactor, max(device.minAvailableVideoZoomFactor, factor))
    }

    private static func lenses(for device: AVCaptureDevice) -> [MobileCamera.Lens] {
        let transitions = device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat($0.doubleValue) }
        let multiplier: CGFloat
        if #available(iOS 18, *) {
            multiplier = device.displayVideoZoomFactorMultiplier
        } else if let wide = device.constituentDevices.firstIndex(where: { $0.deviceType == .builtInWideAngleCamera }),
                  wide > 0, transitions.indices.contains(wide - 1) {
            multiplier = 1 / transitions[wide - 1]
        } else {
            multiplier = 1
        }
        let wide = 1 / multiplier
        var factors = [device.minAvailableVideoZoomFactor, wide] + transitions
        if device.position == .back { factors.append(wide * 2) }
        var labels: Set<String> = []
        return factors.sorted()
            .filter { $0 >= device.minAvailableVideoZoomFactor && $0 <= device.maxAvailableVideoZoomFactor }
            .map { MobileCamera.Lens(factor: $0, displayFactor: $0 * multiplier) }
            .filter { labels.insert($0.title).inserted }
    }

    private func close() {
        rotationObservation = nil
        rotationCoordinator = nil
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

    func capture(completion: @escaping (Result<URL, Error>) -> Void) {
        queue.async {
            guard let output = self.output, self.session?.isRunning == true else {
                completion(.failure(CameraError.unavailable))
                return
            }
            let settings = AVCapturePhotoSettings()
            self.capture = (settings.uniqueID, completion)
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
                guard let data = photo.fileDataRepresentation() else { throw CameraError.photo }
                capture.result(.success(try CapturedPhotoRenderer.saveOriginal(data)))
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

enum CapturedPhotoRenderer {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    static func saveOriginal(_ data: Data) throws -> URL {
        let jpeg = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let original = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2400
              ] as CFDictionary),
              let destination = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CameraError.photo }
        CGImageDestinationAddImage(destination, original, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CameraError.photo }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("jpg")
        try (jpeg as Data).write(to: file, options: .atomic)
        return file
    }

    static func render(_ source: URL, filters: CameraFilters, preview: Bool = false) async throws -> CGImage {
        let task = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            guard let original = CIImage(contentsOf: source, options: [.applyOrientationProperty: true]) else {
                throw CameraError.filter
            }
            let face = filters.distortion.tracksFace ? CameraDistortionFilter.detectFace(in: original) : nil
            try Task.checkCancellation()
            let filtered = filters.apply(to: original, face: face)
            let image = preview ? resized(filtered, to: 960) : filtered
            guard let rendered = context.createCGImage(image, from: image.extent) else { throw CameraError.filter }
            return rendered
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private static func resized(_ image: CIImage, to limit: CGFloat) -> CIImage {
        let scale = min(1, limit / max(image.extent.width, image.extent.height))
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }
}

private enum CameraError: LocalizedError {
    case unavailable, photo, filter

    var errorDescription: String? {
        switch self {
        case .unavailable: "The camera could not start."
        case .photo: "Sombrero could not capture the photo."
        case .filter: "Sombrero could not apply the photo filters."
        }
    }
}
