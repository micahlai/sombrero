import AppKit

final class PhotoCurvePad: PhotoEditorPad {
    var curve = GradeCurve() {
        didSet {
            if let selected, !curve.points.indices.contains(selected) { self.selected = nil }
            needsDisplay = true
        }
    }
    var channel = 0 { didSet { selected = nil; needsDisplay = true } }
    private var selected: Int?
    var onChange: ((GradeCurve) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityLabel("Curve points")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var graph: CGRect { bounds.insetBy(dx: 10, dy: 10) }

    private func display(_ point: CGPoint) -> CGPoint {
        CGPoint(x: graph.minX + point.x * graph.width, y: graph.minY + point.y * graph.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let plot = NSBezierPath(roundedRect: graph, xRadius: 4, yRadius: 4)
        NSGradient(starting: .black.withAlphaComponent(0.10), ending: .white.withAlphaComponent(0.54))?
            .draw(in: plot, angle: 0)
        PolaroidStyle.ink.withAlphaComponent(0.25).setStroke(); plot.stroke()
        let grid = NSBezierPath()
        for index in 1..<4 {
            let coordinate = Double(index) / 4
            grid.move(to: display(CGPoint(x: coordinate, y: 0))); grid.line(to: display(CGPoint(x: coordinate, y: 1)))
            grid.move(to: display(CGPoint(x: 0, y: coordinate))); grid.line(to: display(CGPoint(x: 1, y: coordinate)))
        }
        grid.move(to: display(.zero)); grid.line(to: display(CGPoint(x: 1, y: 1)))
        PolaroidStyle.ink.withAlphaComponent(0.20).setStroke(); grid.stroke()
        let trace = NSBezierPath()
        trace.move(to: display(curve.points[0]))
        for point in curve.points.dropFirst() { trace.line(to: display(point)) }
        let pigment = [PolaroidStyle.ink, .systemRed, .systemGreen, .systemBlue][channel]
        pigment.setStroke(); trace.lineWidth = 1.6; trace.stroke()
        for (index, point) in curve.points.enumerated() {
            marker(at: display(point), radius: selected == index ? 4.6 : 3.5, color: pigment)
        }
        focusRing(in: bounds.insetBy(dx: 1, dy: 1))
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = location(event)
        if let index = curve.points.firstIndex(where: { hypot(p.x - display($0).x, p.y - display($0).y) <= 8 }) {
            selected = index; needsDisplay = true; return
        }
        let point = unit(p)
        guard let index = curve.points.firstIndex(where: { $0.x >= point.x }), index > 0,
              point.x - curve.points[index - 1].x > 0.004, curve.points[index].x - point.x > 0.004 else { return }
        curve.points.insert(point, at: index); selected = index; changed()
    }

    override func mouseDragged(with event: NSEvent) { move(to: unit(location(event))) }

    private func unit(_ point: CGPoint) -> CGPoint {
        CGPoint(x: ((point.x - graph.minX) / graph.width).unit, y: ((point.y - graph.minY) / graph.height).unit)
    }

    private func move(to point: CGPoint) {
        guard let index = selected else { return }
        let x: Double
        if index == 0 || index == curve.points.count - 1 {
            x = curve.points[index].x
        } else {
            x = max(curve.points[index - 1].x + 0.003, min(curve.points[index + 1].x - 0.003, point.x))
        }
        curve.points[index] = CGPoint(x: x, y: point.y); changed()
    }

    func remove() {
        guard let index = selected, index > 0, index < curve.points.count - 1 else { return }
        curve.points.remove(at: index); selected = nil; changed()
    }

    func reset() { selected = nil; curve = GradeCurve(); changed() }

    private func changed() {
        setAccessibilityValue("\(curve.points.count) points")
        onChange?(curve)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 51 || event.keyCode == 117 { remove(); return }
        if event.keyCode == 49 {
            selected = ((selected ?? -1) + 1) % curve.points.count; needsDisplay = true; return
        }
        guard let selected else { super.keyDown(with: event); return }
        var point = curve.points[selected]
        switch event.keyCode {
        case 123: point.x -= 0.01
        case 124: point.x += 0.01
        case 125: point.y -= 0.01
        case 126: point.y += 0.01
        default: super.keyDown(with: event); return
        }
        point.y = Double(point.y).unit; move(to: point)
    }
}

final class PhotoWheelPad: PhotoEditorPad {
    var offset = CGPoint.zero { didSet { needsDisplay = true } }
    var onChange: ((CGPoint) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame); setAccessibilityElement(true)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }
    private var radius: Double { min(bounds.width, bounds.height) / 2 - 6 }

    private static let pigments = NSImage(size: NSSize(width: 190, height: 190), flipped: false) { bounds in
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        for index in 0..<120 {
            let angle = Double(index) * 3
            let wedge = NSBezierPath(); wedge.move(to: center)
            wedge.appendArc(withCenter: center, radius: bounds.width / 2, startAngle: angle, endAngle: angle + 3.8)
            wedge.close()
            PhotoColor(hue: Double(index) / 120, saturation: 0.52, value: 0.91).ink.setFill()
            wedge.fill()
        }
        NSGradient(starting: NSColor(srgbRed: 0.99, green: 0.95, blue: 0.88, alpha: 1),
                   ending: NSColor.white.withAlphaComponent(0))?.draw(in: NSBezierPath(ovalIn: bounds), relativeCenterPosition: .zero)
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = bounds.insetBy(dx: 6, dy: 6)
        Self.pigments.draw(in: circle)
        PolaroidStyle.ink.withAlphaComponent(0.36).setStroke()
        NSBezierPath(ovalIn: circle).stroke()
        marker(at: CGPoint(x: center.x + offset.x * radius, y: center.y + offset.y * radius),
               radius: 4.2, color: PolaroidStyle.ink)
        focusRing(in: bounds.insetBy(dx: 1, dy: 1))
    }

    func change(_ point: CGPoint) {
        let divisor = max(1, hypot(point.x, point.y))
        offset = CGPoint(x: point.x / divisor, y: point.y / divisor)
        setAccessibilityValue("Chroma \(Int(hypot(offset.x, offset.y) * 100))%")
        onChange?(offset)
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); mouseDragged(with: event) }
    override func mouseDragged(with event: NSEvent) {
        let point = location(event)
        change(hypot(point.x - center.x, point.y - center.y) < 3 ? .zero :
                CGPoint(x: (point.x - center.x) / radius, y: (point.y - center.y) / radius))
    }

    override func keyDown(with event: NSEvent) {
        var point = offset
        switch event.keyCode {
        case 123: point.x -= 0.04
        case 124: point.x += 0.04
        case 125: point.y -= 0.04
        case 126: point.y += 0.04
        case 49: point = .zero
        default: super.keyDown(with: event); return
        }
        change(point)
    }
}

final class PhotoRampPad: PhotoEditorPad {
    var stops = PhotoGrade().stops { didSet { needsDisplay = true } }
    var selectedID: UUID?
    var onChange: (([GradeStop]) -> Void)?
    var onSelect: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityLabel("Gradient stops")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var track: CGRect { bounds.insetBy(dx: 13, dy: 12) }

    override func draw(_ dirtyRect: NSRect) {
        let positions = stops.map { CGFloat($0.position) }
        let colors = stops.map { $0.color.ink }
        let gradient = positions.withUnsafeBufferPointer {
            NSGradient(colors: colors, atLocations: $0.baseAddress, colorSpace: .sRGB)
        }
        let path = NSBezierPath(roundedRect: track, xRadius: 4, yRadius: 4)
        gradient?.draw(in: path, angle: 0)
        PolaroidStyle.ink.setStroke(); path.stroke()
        for stop in stops {
            marker(at: CGPoint(x: track.minX + stop.position * track.width, y: track.minY),
                   radius: stop.id == selectedID ? 6 : 4, color: stop.color.ink)
        }
        focusRing(in: bounds.insetBy(dx: 1, dy: 1))
    }

    private func position(_ event: NSEvent) -> Double { ((location(event).x - track.minX) / track.width).unit }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let position = position(event)
        if let nearby = stops.min(by: { abs($0.position - position) < abs($1.position - position) }),
           abs(nearby.position - position) * track.width <= 8 {
            selectedID = nearby.id
        } else {
            let stop = GradeStop(position: position, color: GradeStop.sample(stops, at: position))
            let index = stops.firstIndex { $0.position > position } ?? stops.count - 1
            stops.insert(stop, at: index)
            selectedID = stop.id; onChange?(stops)
        }
        selectionChanged()
    }

    override func mouseDragged(with event: NSEvent) { move(to: position(event)) }

    private func move(to position: Double) {
        guard let index = stops.firstIndex(where: { $0.id == selectedID }),
              index > 0, index < stops.count - 1 else { return }
        stops[index].position = max(stops[index - 1].position + 0.002,
                                          min(stops[index + 1].position - 0.002, position))
        onChange?(stops); selectionChanged()
    }

    func remove() {
        guard let index = stops.firstIndex(where: { $0.id == selectedID }),
              index > 0, index < stops.count - 1 else { return }
        stops.remove(at: index)
        selectedID = stops[index - 1].id
        onChange?(stops); selectionChanged()
    }

    private func selectionChanged() {
        needsDisplay = true
        setAccessibilityValue("\(stops.count) stops. " +
            (stops.first(where: { $0.id == selectedID }).map { "\(Int($0.position * 100))% selected" } ?? ""))
        onSelect?()
    }

    override func keyDown(with event: NSEvent) {
        let index = stops.firstIndex { $0.id == selectedID } ?? 0
        switch event.keyCode {
        case 123: move(to: stops[index].position - 0.01)
        case 124: move(to: stops[index].position + 0.01)
        case 49: selectedID = stops[(index + 1) % stops.count].id; selectionChanged()
        case 51, 117: remove()
        default: super.keyDown(with: event)
        }
    }
}
