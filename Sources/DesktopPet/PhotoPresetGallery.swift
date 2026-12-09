import AppKit
import PetAssets

final class PhotoPresetGallery: NSObject, NSTextFieldDelegate {
    typealias Preview = (PhotoGrade, CGFloat, @escaping (CGImage?) -> Void) -> Void

    let window = PhotoEditorWindow("Photo Presets", size: NSSize(width: 522, height: 354), artwork: "photo-presets-paper")
    var renderPreview: Preview?
    var onLoad: ((PhotoGrade) -> Void)?

    private let store: PhotoPresetStore
    private let heading = PhotoEditorTitle(labelWithString: "Photo Presets")
    private let notice = PolaroidStyle.label(size: 11)
    private let name = PolaroidStyle.label(size: 20)
    private let preview = NSImageView()
    private let previewPlaceholder = PolaroidStyle.label("Select a photo to preview its preset", size: 14)
    private var content: [NSView] = []
    private var tiles: [PhotoPresetStore.Tile] = []
    private var tileButtons: [PhotoPresetTile] = []
    private var page = 0
    private let pageSize = 9
    private var selected: (name: String, grade: PhotoGrade)?
    private var saveGrade: PhotoGrade?
    private var saveImage: Data?
    private var duplicateName: String?
    private var token = UUID()
    private weak var parent: NSWindow?
    private weak var nameField: NSTextField?
    private weak var actionButton: PolaroidButton?
    private lazy var closeButton = PolaroidButton("Close presets", drawing: .close) { [weak self] in self?.dismiss() }

    init(store: PhotoPresetStore = PhotoPresetStore()) {
        self.store = store
        super.init()
        let paper = window.contentView!
        heading.font = AppTypography.font(size: 22)
        heading.textColor = PolaroidStyle.ink
        heading.frame = CGRect(x: 23, y: 304, width: 440, height: 32)
        closeButton.frame = CGRect(x: 468, y: 307, width: 35, height: 28)
        notice.frame = CGRect(x: 23, y: 14, width: 460, height: 17)
        name.textColor = PolaroidStyle.ink
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.setAccessibilityLabel("Preset photo preview")
        previewPlaceholder.alignment = .center
        [heading, closeButton, notice].forEach { paper.addSubview($0) }
        window.onEscape = { [weak self] in self?.dismiss() }
    }

    func showSave(grade: PhotoGrade, from anchor: NSWindow) {
        reset()
        saveGrade = grade
        heading.stringValue = "Save Preset"
        preview.frame = CGRect(x: 23, y: 57, width: 239, height: 229)
        add(preview)
        previewPlaceholder.frame = CGRect(x: 25, y: 156, width: 235, height: 22)
        previewPlaceholder.stringValue = "Preparing photo…"
        add(previewPlaceholder)

        let field = NSTextField(string: "")
        field.isBordered = false; field.isBezeled = false; field.drawsBackground = true
        field.backgroundColor = PolaroidStyle.ink.withAlphaComponent(0.08)
        field.textColor = PolaroidStyle.ink; field.font = AppTypography.font(size: 16)
        field.placeholderString = "Preset name"; field.setAccessibilityLabel("Preset name")
        field.delegate = self
        field.target = self; field.action = #selector(commit)
        field.cell?.sendsActionOnEndEditing = false
        field.frame = CGRect(x: 282, y: 208, width: 213, height: 30)
        nameField = field
        add(field)
        let save = PolaroidButton("Save", drawing: .send) { [weak self] in self?.commit() }
        save.frame = CGRect(x: 367, y: 147, width: 128, height: 31)
        save.isEnabled = false
        actionButton = save
        add(save)
        editorKeys([field, save, closeButton], in: window)
        show(from: anchor)
        window.makeFirstResponder(field)

        let request = token
        renderPreview?(grade, 256) { [weak self] image in
            guard let self, self.token == request else { return }
            guard let image, let jpeg = NSBitmapImageRep(cgImage: image)
                .representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else {
                self.previewPlaceholder.stringValue = "Photo preview unavailable."
                return
            }
            self.saveImage = jpeg
            self.preview.image = NSImage(cgImage: image, size: .zero)
            self.previewPlaceholder.isHidden = true
            self.actionButton?.isEnabled = true
        }
    }

    func showLoad(from anchor: NSWindow) {
        reset()
        heading.stringValue = "Load Preset"
        do { tiles = try store.tiles() }
        catch { notice.stringValue = "Could not read saved presets." }
        page = 0
        layoutGallery()
        show(from: anchor)
        window.makeFirstResponder(tileButtons.first ?? closeButton)
    }

    private func layoutGallery() {
        content.forEach { $0.removeFromSuperview() }; content = []
        tileButtons = []
        let maxPage = max(0, (tiles.count - 1) / pageSize)
        let start = page * pageSize
        for (index, tile) in tiles.dropFirst(start).prefix(pageSize).enumerated() {
            let picture = PhotoPresetTile(index: start + index)
            picture.image = tile.thumbnail.flatMap(NSImage.init(data:))
            picture.isSelected = tile.name == selected?.name
            picture.target = self; picture.action = #selector(selectPicture(_:))
            picture.frame = CGRect(x: 23 + index % 3 * 81, y: 213 - index / 3 * 81, width: 73, height: 73)
            add(picture); tileButtons.append(picture)
        }
        if tiles.isEmpty && notice.stringValue.isEmpty { notice.stringValue = "No saved presets yet." }

        preview.frame = CGRect(x: 278, y: 84, width: 219, height: 171)
        add(preview)
        name.frame = CGRect(x: 278, y: 266, width: 220, height: 24)
        name.stringValue = selected?.name ?? ""
        add(name)
        previewPlaceholder.frame = CGRect(x: 277, y: 152, width: 221, height: 25)
        previewPlaceholder.stringValue = "Select a photo to preview its preset"
        previewPlaceholder.isHidden = selected != nil || tiles.isEmpty
        add(previewPlaceholder)

        let load = PolaroidButton("Load", drawing: .send) { [weak self] in self?.loadSelection() }
        load.frame = CGRect(x: 386, y: 42, width: 110, height: 29)
        load.isEnabled = selected != nil
        actionButton = load
        add(load)

        var keys: [NSView] = tileButtons
        if maxPage > 0 {
            let previous = PolaroidButton("Previous presets", drawing: .previous) { [weak self] in self?.step(-1) }
            let next = PolaroidButton("Next presets", drawing: .next) { [weak self] in self?.step(1) }
            let count = PolaroidStyle.label("\(page + 1) / \(maxPage + 1)", size: 13)
            count.alignment = .center
            previous.isEnabled = page > 0; next.isEnabled = page < maxPage
            previous.frame = CGRect(x: 23, y: 40, width: 35, height: 28)
            count.frame = CGRect(x: 62, y: 44, width: 151, height: 20)
            next.frame = CGRect(x: 220, y: 40, width: 38, height: 28)
            [previous, count, next].forEach(add)
            keys += [previous, next]
        }
        editorKeys(keys + [load, closeButton], in: window)
    }

    private func step(_ direction: Int) {
        let next = page + direction
        guard next >= 0, next * pageSize < tiles.count else { return }
        page = next
        layoutGallery()
        window.makeFirstResponder(tileButtons.first)
    }

    @objc private func selectPicture(_ sender: PhotoPresetTile) {
        guard tiles.indices.contains(sender.tag) else { return }
        token = UUID()
        let request = token
        let tile = tiles[sender.tag]
        selected = nil
        name.stringValue = tile.name
        notice.stringValue = ""
        preview.image = tile.thumbnail.flatMap(NSImage.init(data:))
        previewPlaceholder.isHidden = preview.image != nil
        previewPlaceholder.stringValue = "Preparing preview…"
        tileButtons.forEach { $0.isSelected = $0 === sender }
        do {
            let grade = try store.load(tile.name)
            selected = (tile.name, grade)
            renderPreview?(grade, 440) { [weak self] image in
                guard let self, self.token == request else { return }
                if let image {
                    self.preview.image = NSImage(cgImage: image, size: .zero)
                    self.previewPlaceholder.isHidden = true
                } else if self.preview.image == nil {
                    self.previewPlaceholder.stringValue = "Photo preview unavailable."
                }
            }
        } catch {
            notice.stringValue = error.localizedDescription
            previewPlaceholder.isHidden = true
        }
        actionButton?.isEnabled = selected != nil
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === nameField else { return }
        if field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) != duplicateName {
            duplicateName = nil
            actionButton?.title = "Save"
            notice.stringValue = ""
        }
    }

    @objc private func commit() {
        guard let grade = saveGrade, let saveImage, let nameField else { return }
        let text = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try store.save(grade, name: text, thumbnail: saveImage, replacing: text == duplicateName)
            dismiss()
        } catch PhotoPresetStore.Failure.duplicate {
            duplicateName = text
            actionButton?.title = "Replace"
            notice.stringValue = "Choose Replace or enter a different name."
        } catch {
            notice.stringValue = error.localizedDescription
        }
    }

    private func loadSelection() {
        guard let selected else { return }
        onLoad?(selected.grade)
        dismiss()
    }

    private func add(_ view: NSView) {
        window.contentView?.addSubview(view)
        content.append(view)
    }

    private func show(from anchor: NSWindow) {
        if !window.isVisible {
            let frame = anchor.frame
            window.place(near: NSPoint(x: frame.midX - window.frame.width / 2,
                                       y: frame.midY - window.frame.height / 2),
                         screen: anchor.screen)
        }
        parent = anchor
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
    }

    @discardableResult
    func dismiss(restoreFocus: Bool = true) -> Bool {
        guard parent != nil || window.isVisible else { return false }
        window.orderOut(nil)
        if restoreFocus, parent?.isVisible == true { parent?.makeKey() }
        parent = nil
        reset()
        return true
    }

    private func reset() {
        token = UUID()
        content.forEach { $0.removeFromSuperview() }; content = []
        tiles = []; tileButtons = []; selected = nil
        saveGrade = nil; saveImage = nil; duplicateName = nil
        nameField = nil; actionButton = nil
        preview.image = nil; name.stringValue = ""; notice.stringValue = ""
        previewPlaceholder.isHidden = false
    }
}

private final class PhotoPresetTile: NSButton {
    private static let frameArtwork = MessageArtwork.galleryImage(named: "gallery-square")
    var isSelected = false { didSet { needsDisplay = true } }
    override var mouseDownCanMoveWindow: Bool { false }

    init(index: Int) {
        super.init(frame: .zero)
        tag = index
        setButtonType(.momentaryPushIn)
        isBordered = false
        setAccessibilityLabel("Preset photo \(index + 1)")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let aperture = bounds.insetBy(dx: 5, dy: 5)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: aperture, xRadius: 2, yRadius: 2).addClip()
        if let image {
            image.draw(in: PhotoDrawingView.photoRect(for: image, in: aperture), from: .zero,
                       operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            PolaroidStyle.ink.withAlphaComponent(0.17).setFill()
            aperture.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        Self.frameArtwork?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        if isSelected || isHighlighted || window?.firstResponder === self {
            PolaroidStyle.ink.setStroke()
            let focus = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4)
            focus.lineWidth = isSelected ? 2.1 : 1
            focus.stroke()
        }
    }
}
