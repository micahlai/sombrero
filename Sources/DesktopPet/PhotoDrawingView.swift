import AppKit
import PetCore

struct PhotoStroke: Codable, Equatable {
    var points: [CGPoint]
    let width: CGFloat
    /// Nil identifies an eraser stroke.
    let color: [CGFloat]?

    static func render(_ strokes: [Self], in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.clip(to: rect)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        for stroke in strokes {
            guard let first = stroke.points.first else { continue }
            let width = stroke.width * rect.width
            func position(_ point: CGPoint) -> CGPoint {
                CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
            }
            let start = position(first)
            context.setBlendMode(stroke.color == nil ? .clear : .normal)
            let rgba = stroke.color ?? [0, 0, 0, 1]
            guard rgba.count == 4, let color = CGColor(colorSpace: colorSpace, components: rgba) else { continue }
            context.setFillColor(color)
            context.setStrokeColor(color)
            context.fillEllipse(in: CGRect(x: start.x - width / 2, y: start.y - width / 2, width: width, height: width))
            context.setLineWidth(width)
            context.beginPath()
            context.move(to: start)
            for point in stroke.points.dropFirst() { context.addLine(to: position(point)) }
            context.strokePath()
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }
}

final class PhotoDrawingView: NSView {
    var photo: NSImage? { didSet { needsDisplay = true } }
    var strokes: [PhotoStroke] = [] { didSet { needsDisplay = true } }
    var color = NSColor.systemRed
    var penSize: CGFloat = 6
    var erases = false
    var isDrawingEnabled = false
    var onChange: (() -> Void)?
    private var activeStroke: PhotoStroke?

    static func photoRect(for image: NSImage, in bounds: CGRect) -> CGRect {
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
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
