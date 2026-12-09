import AppKit
import PetAssets

struct PhotoScopes {
    static let diameter = 80
    var histogram = Array(repeating: Array(repeating: 0, count: 128), count: 3)
    var vectors = Array(repeating: 0, count: diameter * diameter)

    // Rec.709 Y'CbCr on display-referred sRGB. Domain is [-0.5, 0.5] on both axes.
    static func chroma(_ color: PhotoColor) -> CGPoint {
        CGPoint(x: (color.blue - color.luma) / 1.8556, y: (color.red - color.luma) / 1.5748)
    }

    init() {}

    init?(image wholeImage: CGImage, aperture: CGSize? = nil) {
        let image: CGImage
        if let aperture, aperture.width > 0, aperture.height > 0 {
            let aspect = aperture.width / aperture.height
            let width = min(Double(wholeImage.width), Double(wholeImage.height) * aspect)
            let height = min(Double(wholeImage.height), Double(wholeImage.width) / aspect)
            let crop = CGRect(x: (Double(wholeImage.width) - width) / 2, y: (Double(wholeImage.height) - height) / 2,
                              width: width, height: height)
            image = wholeImage.cropping(to: crop.integral) ?? wholeImage
        } else {
            image = wholeImage
        }
        let longest = max(image.width, image.height)
        let width = max(1, image.width * 160 / longest), height = max(1, image.height * 160 / longest)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: PhotoRenderer.colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = context.data else { return nil }
        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = raw.assumingMemoryBound(to: UInt8.self)
        for index in stride(from: 0, to: width * height * 4, by: 4) {
            let red = Int(bytes[index]), green = Int(bytes[index + 1]), blue = Int(bytes[index + 2])
            histogram[0][red / 2] += 1
            histogram[1][green / 2] += 1
            histogram[2][blue / 2] += 1
            let color = PhotoColor(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
            let point = Self.chroma(color)
            let size = Self.diameter
            let x = Int((point.x + 0.5).unit * Double(size - 1))
            let y = Int((point.y + 0.5).unit * Double(size - 1))
            vectors[y * size + x] += 1
        }
    }
}

final class PhotoScopeView: NSView {
    var scopes = PhotoScopes() { didSet { needsDisplay = true } }
    private let inks = [NSColor(srgbRed: 0.76, green: 0.22, blue: 0.26, alpha: 1),
                        NSColor(srgbRed: 0.24, green: 0.50, blue: 0.31, alpha: 1),
                        NSColor(srgbRed: 0.20, green: 0.43, blue: 0.67, alpha: 1)]

    override init(frame: CGRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityLabel("RGB histogram and chroma vectorscope")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let half = bounds.width / 2
        let rect = CGRect(x: 12, y: 12, width: half - 22, height: bounds.height - 35)
        title("RGB histogram", x: rect.minX, y: rect.maxY + 6)
        title("Vectorscope", x: half + 12, y: rect.maxY + 6)
        let side = rect.height
        let vector = CGRect(x: half + (half - side) / 2, y: rect.minY, width: side, height: side)
        for graph in [rect, vector] {
            let path = NSBezierPath(roundedRect: graph, xRadius: 5, yRadius: 5)
            PolaroidStyle.ink.withAlphaComponent(0.065).setFill(); path.fill()
            PolaroidStyle.ink.withAlphaComponent(0.30).setStroke(); path.stroke()
        }

        let grid = NSBezierPath()
        for index in 1..<4 {
            let x = rect.minX + Double(index) * rect.width / 4
            grid.move(to: CGPoint(x: x, y: rect.minY)); grid.line(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + Double(index) * rect.height / 4
            grid.move(to: CGPoint(x: rect.minX, y: y)); grid.line(to: CGPoint(x: rect.maxX, y: y))
        }
        PolaroidStyle.ink.withAlphaComponent(0.18).setStroke(); grid.stroke()
        let peak = max(1, scopes.histogram.compactMap { $0.max() }.max() ?? 1)
        for (channel, ink) in zip(scopes.histogram, inks) {
            let trace = NSBezierPath()
            for (index, count) in channel.enumerated() {
                let point = CGPoint(x: rect.minX + Double(index) / Double(channel.count - 1) * rect.width,
                                    y: rect.minY + sqrt(Double(count) / Double(peak)) * (rect.height - 4) + 2)
                if index == 0 { trace.move(to: point) } else { trace.line(to: point) }
            }
            ink.withAlphaComponent(0.82).setStroke(); trace.lineWidth = 1.25; trace.stroke()
        }

        let center = CGPoint(x: vector.midX, y: vector.midY)
        let size = PhotoScopes.diameter
        let step = vector.width * 0.82 / Double(size - 1)
        let vectorPeak = max(1, scopes.vectors.max() ?? 1)
        for (index, count) in scopes.vectors.enumerated() where count > 0 {
            let x = center.x + (Double(index % size) - Double(size - 1) / 2) * step
            let y = center.y + (Double(index / size) - Double(size - 1) / 2) * step
            let alpha = 0.20 + 0.67 * log1p(Double(count)) / log1p(Double(vectorPeak))
            NSColor(srgbRed: 0.25, green: 0.48, blue: 0.48, alpha: alpha).setFill()
            NSBezierPath(ovalIn: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8)).fill()
        }
        let guide = NSBezierPath(ovalIn: vector.insetBy(dx: side * 0.09, dy: side * 0.09))
        let labels = ["R", "Y", "G", "C", "B", "M"]
        for (index, label) in labels.enumerated() {
            let pigment = PhotoColor(hue: Double(index) / 6, saturation: 1, value: 1)
            let direction = PhotoScopes.chroma(pigment)
            let point = CGPoint(x: center.x + direction.x * side * 0.90, y: center.y + direction.y * side * 0.90)
            guide.move(to: center); guide.line(to: point)
            title(label, x: point.x - 4, y: point.y - 5, size: 10)
        }
        PolaroidStyle.ink.withAlphaComponent(0.26).setStroke(); guide.stroke()
        NSBezierPath(ovalIn: CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)).stroke()
    }

    private func title(_ text: String, x: Double, y: Double, size: Double = 12) {
        (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
            .font: AppTypography.font(size: size), .foregroundColor: PolaroidStyle.ink
        ])
    }
}
