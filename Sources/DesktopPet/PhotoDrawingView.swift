import AppKit
import PetCore

final class PhotoDrawingView: NSView {
    var photo: NSImage? { didSet { needsDisplay = true } }
    var strokes: [PhotoStroke] = [] { didSet { needsDisplay = true } }
    var warpDiameter: Double? { didSet { if oldValue != warpDiameter { refreshCursor() } } }
    var onWarp: ((PhotoPush?, Bool) -> Void)?
    private var activePush: PhotoPush?
    var color = NSColor.systemRed
    var penSize: CGFloat = 6 { didSet { if oldValue != penSize { refreshCursor() } } }
    var erases = false
    var isDrawingEnabled = false {
        didSet {
            guard oldValue != isDrawingEnabled else { return }
            if !isDrawingEnabled { finishGesture() }
            refreshCursor()
        }
    }
    var onChange: (() -> Void)?
    private var activeStroke: PhotoStroke?

    static func photoRect(for image: NSImage, in bounds: CGRect) -> CGRect {
        photoRect(for: image.size, in: bounds)
    }

    static func photoRect(for imageSize: CGSize, in bounds: CGRect) -> CGRect {
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    private var photoRect: CGRect? {
        (photo?.size).map { Self.photoRect(for: $0, in: bounds) }
    }

    func undoStroke() {
        guard activeStroke == nil, !strokes.isEmpty else { return }
        strokes.removeLast()
        onChange?()
    }

    func refreshCursor() { window?.invalidateCursorRects(for: self) }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard isDrawingEnabled, !visibleRect.isEmpty else { return }
        let localDiameter = warpDiameter.flatMap { diameter in photoRect.map { $0.width * diameter } } ?? penSize
        let diameter = convert(NSSize(width: localDiameter, height: localDiameter), to: nil).width
        let side = ceil(diameter) + 6
        let size = NSSize(width: side, height: side)
        let center = NSPoint(x: side / 2, y: side / 2)
        let image = NSImage(size: size, flipped: false) { _ in
            let circle = NSBezierPath(ovalIn: NSRect(x: center.x - diameter / 2, y: center.y - diameter / 2,
                                                      width: diameter, height: diameter))
            NSColor.black.setStroke()
            circle.lineWidth = 2.5
            circle.stroke()
            NSColor.white.setStroke()
            circle.lineWidth = 1
            circle.stroke()
            return true
        }
        addCursorRect(visibleRect, cursor: NSCursor(image: image, hotSpot: center))
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        isDrawingEnabled ? super.hitTest(point) : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let photoRect, let context = NSGraphicsContext.current?.cgContext else { return }
        let preview = activeStroke.map { strokes + [$0] } ?? strokes
        PhotoStroke.render(preview, in: photoRect, context: context)
    }

    override func mouseDown(with event: NSEvent) {
        guard isDrawingEnabled, let rect = photoRect,
              rect.intersection(bounds).contains(convert(event.locationInWindow, from: nil)) else { return }
        let start = point(for: event, in: rect)
        if let warpDiameter {
            activePush = PhotoPush(points: [start], radius: warpDiameter / 2)
        } else if let color = color.usingColorSpace(.sRGB) {
            activeStroke = PhotoStroke(points: [start], width: penSize / rect.width,
                                       color: erases ? nil : [color.redComponent, color.greenComponent, color.blueComponent, 1])
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let rect = photoRect else { return }
        let location = point(for: event, in: rect)
        if activePush != nil, activePush?.points.last != location {
            activePush?.points.append(location)
            onWarp?(activePush, false)
        } else if activeStroke != nil {
            activeStroke?.points.append(location)
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) { finishGesture() }

    func finishGesture() {
        if let push = activePush {
            activePush = nil
            onWarp?(push.points.count > 1 ? push : nil, true)
        }
        if let stroke = activeStroke {
            activeStroke = nil
            strokes.append(stroke)
            onChange?()
        }
    }

    private func point(for event: NSEvent, in rect: CGRect) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: (min(bounds.maxX, max(bounds.minX, point.x)) - rect.minX) / rect.width,
                       y: (min(bounds.maxY, max(bounds.minY, point.y)) - rect.minY) / rect.height)
    }

    func flattenedPhoto() throws -> URL {
        guard let photo, let source = photo.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try Self.export(source, ink: strokes)
    }

    static func export(_ source: CGImage, ink: [PhotoStroke], keepsResolution: Bool = false) throws -> URL {
        let scale = keepsResolution ? 1 : min(1, 3000 / CGFloat(max(source.width, source.height)))
        let width = max(1, Int(CGFloat(source.width) * scale))
        let height = max(1, Int(CGFloat(source.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(source, in: rect)
        PhotoStroke.render(ink, in: rect, context: context)
        guard let flattened = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        let bitmap = NSBitmapImageRep(cgImage: flattened)
        let limit = MessageMediaTypes.maximumImageBytes
        let data: Data
        let suffix: String
        if !keepsResolution, let png = bitmap.representation(using: .png, properties: [:]), png.count <= limit {
            data = png; suffix = "png"
        } else if let jpeg = [0.92, 0.82, 0.68, 0.50, 0.30].lazy
            .compactMap({ bitmap.representation(using: .jpeg, properties: [.compressionFactor: $0]) })
            .first(where: { $0.count <= limit }) {
            data = jpeg; suffix = "jpg"
        } else {
            throw CocoaError(.fileWriteUnknown)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(suffix)
        try data.write(to: url, options: .atomic)
        return url
    }
}
