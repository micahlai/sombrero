import CoreGraphics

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
