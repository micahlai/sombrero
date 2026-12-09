import AppKit
import PetAssets

final class PhotoColorPicker {
    enum Target: Equatable {
        case ink
        case gradient(UUID)
    }

    let window = PhotoEditorWindow("Pigment picker", size: NSSize(width: 248, height: 244), artwork: "pigment-picker-paper")
    private let square = HueValueSquare()
    private let saturation = PhotoEditorSlider("Saturation", range: 0...1, value: 1)
    private weak var anchorWindow: NSWindow?
    private var monitor: Any?
    private var deactivation: NSObjectProtocol?
    private(set) var target: Target?
    var onColor: ((Target, PhotoColor) -> Void)?

    init() {
        let paper = window.contentView!
        square.frame = CGRect(x: 24, y: 35, width: 200, height: 200)
        saturation.frame = CGRect(x: 24, y: 9, width: 200, height: 23)
        paper.addSubview(square); paper.addSubview(saturation)
        editorKeys([square, saturation], in: window)
        window.level = .floating
        square.onChange = { [weak self] in self?.emit() }
        saturation.onChange = { [weak self] value in
            self?.square.saturation = value
            self?.emit()
        }
        window.onEscape = { [weak self] in self?.dismiss() }
        deactivation = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                                               object: nil, queue: .main) { [weak self] _ in
            self?.dismiss(restoreFocus: false)
        }
    }

    func open(_ target: Target, color: PhotoColor, beside anchor: NSView) {
        guard let parent = anchor.window else { return }
        self.target = target
        anchorWindow = parent
        let value = max(color.red, color.green, color.blue)
        let chroma = value - min(color.red, color.green, color.blue)
        if chroma > 0.00001 {
            var hue: CGFloat = 0
            color.ink.getHue(&hue, saturation: nil, brightness: nil, alpha: nil)
            square.hue = hue
        }
        square.value = value
        if value > 0 { square.saturation = chroma / value }
        saturation.value = square.saturation
        updateSaturationWash()
        let anchorRect = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        window.place(near: NSPoint(x: anchorRect.maxX + 8, y: anchorRect.midY - window.frame.height / 2),
                     screen: parent.screen)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(square)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) {
                [weak self] event in
                guard let self else { return event }
                if event.type == .keyDown {
                    if event.keyCode == 53 { self.dismiss(); return nil }
                } else if event.window !== self.window {
                    self.dismiss(restoreFocus: false)
                }
                return event
            }
        }
    }

    @discardableResult
    func dismiss(restoreFocus: Bool = true) -> Bool {
        guard target != nil else { return false }
        let wasKey = window.isKeyWindow
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        target = nil
        window.orderOut(nil)
        if wasKey && restoreFocus, anchorWindow?.isVisible == true { anchorWindow?.makeKey() }
        anchorWindow = nil
        return true
    }

    private func emit() {
        updateSaturationWash()
        if let target {
            onColor?(target, PhotoColor(hue: square.hue, saturation: square.saturation, value: square.value))
        }
    }

    private func updateSaturationWash() {
        saturation.wash = (.white, PhotoColor(hue: square.hue, saturation: 1, value: 0.93).ink)
        saturation.needsDisplay = true
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let deactivation { NotificationCenter.default.removeObserver(deactivation) }
    }
}

private final class HueValueSquare: PhotoEditorPad {
    private static let paper = MessageArtwork.galleryImage(named: "picker-pigment")
    private static let pigments = [
        NSColor(srgbRed: 0.92, green: 0.22, blue: 0.15, alpha: 1),
        NSColor(srgbRed: 0.96, green: 0.82, blue: 0.25, alpha: 1),
        NSColor(srgbRed: 0.34, green: 0.76, blue: 0.37, alpha: 1),
        NSColor(srgbRed: 0.23, green: 0.73, blue: 0.74, alpha: 1),
        NSColor(srgbRed: 0.27, green: 0.40, blue: 0.82, alpha: 1),
        NSColor(srgbRed: 0.77, green: 0.29, blue: 0.68, alpha: 1)
    ]
    var hue = 0.0 { didSet { updated() } }
    var value = 1.0 { didSet { updated() } }
    var saturation = 1.0 { didSet { updated() } }
    var onChange: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel("Hue and brightness")
        updated()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var field: CGRect { bounds.insetBy(dx: 6, dy: 6) }

    override func draw(_ dirtyRect: NSRect) {
        let paperEdge = NSBezierPath(roundedRect: field, xRadius: 5, yRadius: 5)
        NSGraphicsContext.saveGraphicsState()
        paperEdge.addClip()
        let pigmentColors = Self.pigments + Self.pigments.prefix(1)
        let pigments = pigmentColors.map { $0.blended(withFraction: 1 - saturation, of: .white) ?? $0 }
        NSGradient(colors: pigments)?.draw(in: field, angle: 0)
        NSGradient(starting: .black, ending: .black.withAlphaComponent(0))?.draw(in: field, angle: 90)
        if let paper = Self.paper {
            paper.draw(in: field, from: .zero, operation: .multiply, fraction: 0.83)
            paper.draw(in: field, from: .zero, operation: .softLight, fraction: 0.31)
        }
        NSGraphicsContext.restoreGraphicsState()
        PolaroidStyle.ink.withAlphaComponent(0.54).setStroke(); paperEdge.stroke()
        marker(at: CGPoint(x: field.minX + hue * field.width, y: field.minY + value * field.height),
               radius: 5, color: PhotoColor(hue: hue, saturation: saturation, value: value).ink)
        if window?.firstResponder === self {
            let corners = NSBezierPath()
            let focus = field.insetBy(dx: -4, dy: -4)
            for (x, dx) in [(focus.minX, 1.0), (focus.maxX, -1.0)] {
                for (y, dy) in [(focus.minY, 1.0), (focus.maxY, -1.0)] {
                    corners.move(to: CGPoint(x: x + dx * 9, y: y))
                    corners.line(to: CGPoint(x: x, y: y))
                    corners.line(to: CGPoint(x: x, y: y + dy * 9))
                }
            }
            PolaroidStyle.ink.withAlphaComponent(0.68).setStroke()
            corners.lineCapStyle = .round; corners.stroke()
        }
    }

    private func updated() {
        needsDisplay = true
        setAccessibilityValue("Hue \(Int(hue * 360))°, brightness \(Int(value * 100))%")
    }

    private func drag(_ event: NSEvent) {
        let point = location(event)
        hue = ((point.x - field.minX) / field.width).unit
        value = ((point.y - field.minY) / field.height).unit
        onChange?()
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); drag(event) }
    override func mouseDragged(with event: NSEvent) { drag(event) }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: hue = (hue - 0.01).unit
        case 124: hue = (hue + 0.01).unit
        case 125: value = (value - 0.01).unit
        case 126: value = (value + 0.01).unit
        default: super.keyDown(with: event); return
        }
        onChange?()
    }
}
