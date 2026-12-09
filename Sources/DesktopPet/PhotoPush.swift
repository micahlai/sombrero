import CoreImage

struct PhotoPush: Codable, Equatable {
    var points: [CGPoint]
    let radius: Double

    var isValid: Bool {
        radius.isFinite && (0.004...0.5).contains(radius)
            && points.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) }
    }
}

/// A resolution-independent inverse field. Each push samples the prior field,
/// so overlaps accumulate without resampling the photograph itself.
struct PhotoPushField {
    private let width = 384
    private let height: Int
    private var coordinates: [SIMD4<Float>]

    init(aspect: Double) {
        let width = self.width
        let height = min(768, max(32, Int(Double(width) / aspect)))
        self.height = height
        coordinates = (0..<(width * height)).map { index in
            SIMD4((Float(index % width) + 0.5) / Float(width),
                  (Float(index / width) + 0.5) / Float(height), 0, 1)
        }
    }

    mutating func append(_ stroke: PhotoPush) {
        let radius = stroke.radius * Double(width)
        for (start, end) in zip(stroke.points, stroke.points.dropFirst()) {
            let dx = (end.x - start.x) * Double(width)
            let dy = (end.y - start.y) * Double(height)
            let distance = hypot(dx, dy)
            guard distance > 0 else { continue }
            let count = Int(ceil(distance / (radius * 0.22)))
            for step in 0..<count {
                let progress = (Double(step) + 0.5) / Double(count)
                push(x: start.x * Double(width) + dx * progress - 0.5,
                     y: start.y * Double(height) + dy * progress - 0.5,
                     dx: dx / Double(count), dy: dy / Double(count), radius: radius)
            }
        }
    }

    private mutating func push(x: Double, y: Double, dx: Double, dy: Double, radius: Double) {
        let minX = max(0, Int(floor(x - radius))), maxX = min(width - 1, Int(ceil(x + radius)))
        let minY = max(0, Int(floor(y - radius))), maxY = min(height - 1, Int(ceil(y + radius)))
        guard minX <= maxX, minY <= maxY else { return }
        var patch: [(Int, SIMD4<Float>)] = []
        patch.reserveCapacity((maxX - minX + 1) * (maxY - minY + 1))
        for row in minY...maxY {
            for column in minX...maxX {
                let nx = (Double(column) - x) / radius, ny = (Double(row) - y) / radius
                let falloff = 1 - nx * nx - ny * ny
                guard falloff > 0 else { continue }
                let strength = falloff * falloff * 0.85
                patch.append((row * width + column,
                              sample(x: Double(column) - dx * strength, y: Double(row) - dy * strength)))
            }
        }
        for (index, coordinate) in patch { coordinates[index] = coordinate }
    }

    private func sample(x: Double, y: Double) -> SIMD4<Float> {
        let x = min(Double(width - 1), max(0, x)), y = min(Double(height - 1), max(0, y))
        let left = Int(x), bottom = Int(y)
        let right = min(left + 1, width - 1), top = min(bottom + 1, height - 1)
        let u = Float(x - Double(left)), v = Float(y - Double(bottom))
        let a = coordinates[bottom * width + left] * (1 - u) + coordinates[bottom * width + right] * u
        let b = coordinates[top * width + left] * (1 - u) + coordinates[top * width + right] * u
        return a * (1 - v) + b * v
    }

    func image(in extent: CGRect) -> CIImage {
        let data = coordinates.withUnsafeBytes { Data($0) }
        return CIImage(bitmapData: data, bytesPerRow: width * MemoryLayout<SIMD4<Float>>.stride,
                       size: CGSize(width: width, height: height), format: .RGBAf, colorSpace: nil)
            // Bitmap rows start at the top. The displacement grid and drag
            // coordinates increase upward from the bottom of the photo.
            .transformed(by: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: Double(height)))
            .clampedToExtent()
            .transformed(by: CGAffineTransform(a: extent.width / Double(width), b: 0, c: 0,
                                               d: extent.height / Double(height), tx: extent.minX, ty: extent.minY))
    }
}
