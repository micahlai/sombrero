import AppKit
import PetCore

final class PhotoDrawingView: NSView {
    var photo: NSImage? { didSet { needsDisplay = true } }
    var strokes: [PhotoStroke] = [] { didSet { needsDisplay = true } }
    var color = NSColor.systemRed
    var penSize: CGFloat = 6 { didSet { if oldValue != penSize { refreshCursor() } } }
    var erases = false
    var isDrawingEnabled = false {
        didSet {
            guard oldValue != isDrawingEnabled else { return }
            if !isDrawingEnabled { activeStroke = nil; needsDisplay = true }
            refreshCursor()
        }
    }
    var onChange: (() -> Void)?
    private var activeStroke: PhotoStroke?

    static func photoRect(for image: NSImage, in bounds: CGRect) -> CGRect {
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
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
        let diameter = convert(NSSize(width: penSize, height: penSize), to: nil).width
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

    override func hitTest(_ point: NSPoint) -> NSView? {
        isDrawingEnabled ? super.hitTest(point) : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let photo, let context = NSGraphicsContext.current?.cgContext else { return }
        let preview = activeStroke.map { strokes + [$0] } ?? strokes
        PhotoStroke.render(preview, in: Self.photoRect(for: photo, in: bounds), context: context)
    }

    override func mouseDown(with event: NSEvent) {
        guard isDrawingEnabled, let photo, let color = color.usingColorSpace(.sRGB) else { return }
        let rect = Self.photoRect(for: photo, in: bounds)
        activeStroke = PhotoStroke(points: [point(for: event, in: rect)], width: penSize / rect.width,
                                   color: erases ? nil : [color.redComponent, color.greenComponent, color.blueComponent, 1])
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let photo else { return }
        activeStroke?.points.append(point(for: event, in: Self.photoRect(for: photo, in: bounds)))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let stroke = activeStroke else { return }
        activeStroke = nil
        strokes.append(stroke)
        onChange?()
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
        let scale = min(1, 3000 / CGFloat(max(source.width, source.height)))
        let width = max(1, Int(CGFloat(source.width) * scale))
        let height = max(1, Int(CGFloat(source.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        photo.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        PhotoStroke.render(strokes, in: rect, context: context)
        guard let flattened = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        let bitmap = NSBitmapImageRep(cgImage: flattened)
        let png = bitmap.representation(using: .png, properties: [:])
        let data: Data
        let suffix: String
        if let png, png.count <= MessageMediaTypes.maximumImageBytes {
            data = png; suffix = "png"
        } else if let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9]),
                  jpeg.count <= MessageMediaTypes.maximumImageBytes {
            data = jpeg; suffix = "jpg"
        } else {
            throw CocoaError(.fileWriteUnknown)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(suffix)
        try data.write(to: url, options: .atomic)
        return url
    }
}
