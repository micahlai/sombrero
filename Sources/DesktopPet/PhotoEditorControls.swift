import AppKit
import PetAssets

extension PhotoColor {
    var ink: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

    init(_ color: NSColor) {
        let rgb = color.usingColorSpace(.sRGB) ?? .black
        self.init(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
    }
}

final class PhotoEditorWindow: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(_ title: String, size: NSSize, artwork: String) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.title = title
        isReleasedWhenClosed = false
        hidesOnDeactivate = true
        isOpaque = false; backgroundColor = .clear
        hasShadow = true; isMovableByWindowBackground = false
        setAccessibilityLabel(title)
        contentView = PhotoEditorPaper(frame: NSRect(origin: .zero, size: size), artwork: artwork)
    }

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    func place(near origin: NSPoint, screen: NSScreen?) {
        guard let screen = screen ?? NSScreen.main else { return }
        let bounds = screen.visibleFrame
        setFrameOrigin(NSPoint(x: min(max(bounds.minX, origin.x), max(bounds.minX, bounds.maxX - frame.width)),
                               y: min(max(bounds.minY, origin.y), max(bounds.minY, bounds.maxY - frame.height))))
    }
}

final class PhotoEditorPaper: NSView {
    private let artwork: NSImage?

    init(frame: NSRect, artwork: String) {
        self.artwork = MessageArtwork.galleryImage(named: artwork)
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        if let artwork {
            artwork.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            let rim = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 9, yRadius: 9)
            NSColor(srgbRed: 0.98, green: 0.91, blue: 0.77, alpha: 1).setFill()
            rim.fill()
            PolaroidStyle.ink.setStroke(); rim.lineWidth = 2; rim.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

final class PhotoEditorTitle: NSTextField {
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

class PhotoEditorPad: NSView {
    var isEditingEnabled = true
    override var acceptsFirstResponder: Bool { isEditingEnabled }
    override var mouseDownCanMoveWindow: Bool { false }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    func location(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }

    func focusRing(in rect: CGRect) {
        guard window?.firstResponder === self else { return }
        PolaroidStyle.ink.setStroke()
        let ring = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)
        ring.setLineDash([2, 2], count: 2, phase: 0)
        ring.stroke()
    }

    func marker(at position: CGPoint, radius: CGFloat, color: NSColor) {
        let outline = NSBezierPath(ovalIn: CGRect(x: position.x - radius, y: position.y - radius,
                                                 width: radius * 2, height: radius * 2))
        color.setFill(); outline.fill()
        NSColor.white.withAlphaComponent(0.92).setStroke()
        outline.lineWidth = 3; outline.stroke()
        PolaroidStyle.ink.setStroke()
        outline.lineWidth = 1.2; outline.stroke()
    }
}

final class PhotoEditorSlider: PhotoEditorPad {
    let range: ClosedRange<Double>
    private let neutral: Double?
    private let label: String
    var value: Double { didSet { needsDisplay = true; setAccessibilityValue(NSNumber(value: value)) } }
    var onChange: ((Double) -> Void)?
    var valueLabel: ((Double) -> String)?
    var wash: (NSColor, NSColor)?

    init(_ label: String, range: ClosedRange<Double>, value: Double, neutral: Double? = nil) {
        self.label = label; self.range = range; self.value = value; self.neutral = neutral
        super.init(frame: .zero)
        setAccessibilityElement(true); setAccessibilityRole(.slider); setAccessibilityLabel(label)
        setAccessibilityValue(NSNumber(value: value))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var track: CGRect {
        CGRect(x: 9, y: bounds.height * (valueLabel == nil ? 0.5 : 0.28) - 3,
               width: max(1, bounds.width - 18), height: 6)
    }

    private func x(_ value: Double) -> Double {
        track.minX + track.width * (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3)
        let colors = wash ?? (PolaroidStyle.ink.withAlphaComponent(0.12), PolaroidStyle.ink.withAlphaComponent(0.35))
        NSGradient(starting: colors.0, ending: colors.1)?.draw(in: path, angle: 0)
        PolaroidStyle.ink.withAlphaComponent(0.29).setStroke()
        path.stroke()
        if let neutral {
            NSBezierPath(rect: CGRect(x: x(neutral), y: track.minY - 2, width: 0.7, height: 10)).stroke()
        }
        marker(at: CGPoint(x: x(value), y: track.midY), radius: 4.8,
               color: NSColor(srgbRed: 0.70, green: 0.43, blue: 0.25, alpha: 1))
        if let valueLabel {
            let attrs: [NSAttributedString.Key: Any] = [.font: AppTypography.font(size: 13), .foregroundColor: PolaroidStyle.ink]
            (label as NSString).draw(at: CGPoint(x: 8, y: bounds.height - 17), withAttributes: attrs)
            let caption = valueLabel(value) as NSString
            caption.draw(at: CGPoint(x: bounds.width - 8 - caption.size(withAttributes: attrs).width,
                                     y: bounds.height - 17), withAttributes: attrs)
        }
        focusRing(in: bounds.insetBy(dx: 1, dy: 1))
    }

    private func change(to value: Double) {
        let next = max(range.lowerBound, min(range.upperBound, value))
        guard isEditingEnabled, next != self.value else { return }
        self.value = next
        onChange?(next)
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    private func drag(_ event: NSEvent) {
        let unit = ((location(event).x - track.minX) / track.width).unit
        var next = range.lowerBound + (range.upperBound - range.lowerBound) * unit
        if let neutral, abs(x(neutral) - location(event).x) <= 3 { next = neutral }
        change(to: next)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2, let neutral { change(to: neutral) } else { drag(event) }
    }

    override func mouseDragged(with event: NSEvent) { drag(event) }

    override func accessibilityPerformIncrement() -> Bool { increment(1); return true }
    override func accessibilityPerformDecrement() -> Bool { increment(-1); return true }

    private func increment(_ direction: Double) {
        change(to: value + direction * (range.upperBound - range.lowerBound) / 100)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 125: increment(-1)
        case 124, 126: increment(1)
        case 49:
            if let neutral { change(to: neutral) } else { super.keyDown(with: event) }
        default: super.keyDown(with: event)
        }
    }
}

final class PhotoEditorSwatch: NSButton {
    var pigment = NSColor.systemRed { didSet { needsDisplay = true } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isBordered = false; setButtonType(.momentaryPushIn)
        setAccessibilityLabel("Color swatch")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 4), xRadius: 4, yRadius: 5)
        let paint = pigment.withAlphaComponent(isEnabled ? 0.86 : 0.4)
        NSGradient(starting: paint.blended(withFraction: 0.26, of: .white) ?? paint, ending: paint)?
            .draw(in: path, angle: 27)
        PolaroidStyle.ink.setStroke()
        path.lineWidth = window?.firstResponder === self ? 2.2 : 1.1
        path.stroke()
    }
}

func editorKeys(_ views: [NSView], in window: NSWindow) {
    for (index, view) in views.enumerated() { view.nextKeyView = views[(index + 1) % views.count] }
    window.initialFirstResponder = views.first
}
