import AppKit
import PetAssets

final class PhotoGradeEditors {
    private enum Page: Int, CaseIterable { case basic, wheels, map }

    let picker = PhotoColorPicker()
    let presets: PhotoPresetGallery
    let curves = PhotoEditorWindow("Curves", size: NSSize(width: 290, height: 258), artwork: "curves-paper")
    let color = PhotoEditorWindow("Color Editor", size: NSSize(width: 342, height: 290), artwork: "color-editor-paper")
    let scopes = PhotoEditorWindow("Histogram + Vectorscope", size: NSSize(width: 436, height: 222), artwork: "photo-scopes-paper")
    var onGrade: ((PhotoGrade) -> Void)?
    var isEditable = true {
        didSet {
            guard oldValue != isEditable else { return }
            for window in [curves, color] {
                window.contentView?.alphaValue = isEditable ? 1 : 0.65
            }
        }
    }

    private var grade = PhotoGrade()
    private let curve = PhotoCurvePad(frame: CGRect(x: 20, y: 65, width: 250, height: 135))
    private let scope = PhotoScopeView(frame: CGRect(x: 8, y: 8, width: 420, height: 173))
    private var page = Page.basic
    private var pageViews: [NSView] = []
    private var pageKeys: [NSView] = []
    private var footerKeys: [NSView] = []
    private var arrowKeys: [NSView] = []
    private var tabs: [PolaroidButton] = []
    private var sliderValues: [PhotoEditorSlider] = []
    private var wheelPads: [PhotoWheelPad] = []
    private var pageTitle = PolaroidStyle.label("Basic", size: 17)
    private var ramp: PhotoRampPad?
    private var swatch: PhotoEditorSwatch?
    private var removeStop: PolaroidButton?
    private var selectedStop: UUID?
    private var positioned = false
    private var displayObserver: NSObjectProtocol?

    init(presetStore: PhotoPresetStore = PhotoPresetStore()) {
        presets = PhotoPresetGallery(store: presetStore)
        presets.onLoad = { [weak self] grade in
            guard let self, self.isEditable else { return }
            self.setGrade(grade)
            self.publish()
        }
        for window in [curves, color, scopes] {
            let title = PhotoEditorTitle(labelWithString: window.title)
            title.font = AppTypography.font(size: 20); title.textColor = PolaroidStyle.ink
            let bounds = window.contentView!.bounds
            title.frame = CGRect(x: 18, y: bounds.height - 34, width: bounds.width - 36, height: 27)
            window.contentView!.addSubview(title)
            window.onEscape = { [weak self] in
                _ = self?.dismissTransient()
            }
        }
        scopes.contentView!.addSubview(scope)
        configureCurves()
        configureColor()
        displayObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                  object: nil, queue: .main) { [weak self] _ in
            self?.clampPositions()
        }
    }

    deinit { if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) } }

    var isVisible: Bool { color.isVisible }

    func show(for owner: NSWindow) {
        guard !isVisible else { return }
        let ownerFrame = owner.frame
        let windows = [curves, color, scopes]
        if !positioned {
            let origins = [
                CGPoint(x: ownerFrame.minX - curves.frame.width - 12, y: ownerFrame.maxY - curves.frame.height),
                CGPoint(x: ownerFrame.maxX + 12, y: ownerFrame.maxY - color.frame.height),
                CGPoint(x: ownerFrame.maxX + 12, y: ownerFrame.maxY - color.frame.height - scopes.frame.height - 12)
            ]
            for (window, origin) in zip(windows, origins) { window.place(near: origin, screen: owner.screen) }
            positioned = true
        } else {
            clampPositions(fallback: owner.screen)
        }
        windows.forEach { $0.orderFront(nil) }
    }

    private func clampPositions(fallback: NSScreen? = nil) {
        guard positioned else { return }
        for window in [curves, color, scopes, picker.window, presets.window] {
            window.place(near: window.frame.origin, screen: window.screen ?? fallback)
        }
    }

    func hide(allPickers: Bool = false) {
        if allPickers || picker.target != .ink { picker.dismiss(restoreFocus: false) }
        presets.dismiss(restoreFocus: false)
        for window in [curves, color, scopes] { window.orderOut(nil) }
    }

    func setGrade(_ value: PhotoGrade) {
        grade = value
        if !grade.stops.contains(where: { $0.id == selectedStop }) {
            selectedStop = grade.stops.first?.id
        }
        refresh()
    }

    func showScopes(_ value: PhotoScopes) { scope.scopes = value }
    func dismissTransient() -> Bool {
        if picker.dismiss() { return true }
        return presets.dismiss()
    }

    private func publish() {
        guard isEditable else { refresh(); return }
        onGrade?(grade)
    }

    private func configureCurves() {
        let paper = curves.contentView!
        paper.addSubview(curve)
        tabs = ["RGB", "Red", "Green", "Blue"].enumerated().map { index, name in
            let tab = PolaroidButton(name) { [weak self] in
                self?.curve.channel = index
                self?.refresh()
            }
            tab.frame = CGRect(x: 16 + index * 65, y: 193, width: 64, height: 25)
            paper.addSubview(tab)
            return tab
        }
        curve.onChange = { [weak self] value in
            guard let self else { return }
            self.grade.curves[self.curve.channel] = value
            self.publish()
        }
        let remove = PolaroidButton("Remove point") { [weak self] in self?.curve.remove() }
        let reset = PolaroidButton("Reset curve") { [weak self] in self?.curve.reset() }
        remove.frame = CGRect(x: 30, y: 40, width: 112, height: 25)
        reset.frame = CGRect(x: 157, y: 40, width: 100, height: 25)
        paper.addSubview(remove); paper.addSubview(reset)
        let presets = addPresetButtons(to: curves, y: 11)
        editorKeys(tabs + [curve, remove, reset] + presets, in: curves)
        refresh()
    }

    private func configureColor() {
        let paper = color.contentView!
        let previous = PolaroidButton("Previous color editing page", drawing: .previous) { [weak self] in self?.step(-1) }
        let next = PolaroidButton("Next color editing page", drawing: .next) { [weak self] in self?.step(1) }
        arrowKeys = [previous, next]
        previous.frame = CGRect(x: 37, y: 220, width: 28, height: 30)
        next.frame = CGRect(x: 277, y: 220, width: 28, height: 30)
        pageTitle.alignment = .center
        pageTitle.frame = CGRect(x: 67, y: 222, width: 208, height: 23)
        paper.addSubview(previous); paper.addSubview(next); paper.addSubview(pageTitle)
        footerKeys = addPresetButtons(to: color, y: 29)
        buildPage()
    }

    private func addPresetButtons(to anchor: PhotoEditorWindow, y: CGFloat) -> [NSView] {
        let save = PolaroidButton("Save Preset") { [weak self, weak anchor] in
            guard let self, let anchor, self.isEditable else { return }
            self.picker.dismiss(restoreFocus: false)
            self.presets.showSave(grade: self.grade, from: anchor)
        }
        let load = PolaroidButton("Load Preset") { [weak self, weak anchor] in
            guard let self, let anchor, self.isEditable else { return }
            self.picker.dismiss(restoreFocus: false)
            self.presets.showLoad(from: anchor)
        }
        save.frame = CGRect(x: 18, y: y, width: 115, height: 24)
        load.frame = CGRect(x: anchor.frame.width - 133, y: y, width: 115, height: 24)
        anchor.contentView?.addSubview(save)
        anchor.contentView?.addSubview(load)
        return [save, load]
    }

    private func step(_ direction: Int) {
        if case .gradient = picker.target { picker.dismiss() }
        page = Page(rawValue: (page.rawValue + direction + Page.allCases.count) % Page.allCases.count)!
        buildPage()
    }

    private func addPage(_ view: NSView, frame: CGRect, key: Bool = false) {
        view.frame = frame; color.contentView!.addSubview(view); pageViews.append(view)
        if key { pageKeys.append(view) }
    }

    private func buildPage() {
        pageViews.forEach { $0.removeFromSuperview() }
        pageViews = []; pageKeys = []; sliderValues = []; wheelPads = []
        ramp = nil; swatch = nil; removeStop = nil
        switch page {
        case .basic:
            pageTitle.stringValue = "Basic"
            for (index, title) in ["Temperature", "Tint", "Saturation", "Vibrance"].enumerated() {
                let slider = signedSlider(title)
                slider.onChange = { [weak self] value in self?.grade.basic[index] = value; self?.publish() }
                sliderValues.append(slider)
                addPage(slider, frame: CGRect(x: 28, y: 183 - index * 35, width: 286, height: 32), key: true)
            }
        case .wheels:
            pageTitle.stringValue = "Wheels"
            for (index, title) in ["Shadows", "Midtones", "Highlights"].enumerated() {
                let x = 16 + index * 105
                let label = PolaroidStyle.label(title, size: 13)
                label.alignment = .center
                addPage(label, frame: CGRect(x: x, y: 198, width: 100, height: 17))
                let wheel = PhotoWheelPad(frame: .zero)
                wheel.setAccessibilityLabel("\(title) color wheel")
                wheel.onChange = { [weak self] offset in self?.grade.wheels[index].offset = offset; self?.publish() }
                wheelPads.append(wheel)
                addPage(wheel, frame: CGRect(x: x + 9, y: 116, width: 82, height: 82), key: true)
                let luminance = signedSlider("Light")
                luminance.setAccessibilityLabel("\(title) luminance")
                luminance.onChange = { [weak self] value in self?.grade.wheels[index].luminance = value; self?.publish() }
                sliderValues.append(luminance)
                addPage(luminance, frame: CGRect(x: x + 5, y: 86, width: 90, height: 32), key: true)
                let reset = PolaroidButton("Reset") { [weak self] in
                    self?.grade.wheels[index] = GradeWheel(); self?.refresh(); self?.publish()
                }
                reset.setAccessibilityLabel("Reset \(title.lowercased())")
                addPage(reset, frame: CGRect(x: x + 17, y: 69, width: 66, height: 20), key: true)
            }
        case .map:
            pageTitle.stringValue = "Color Map"
            let ramp = PhotoRampPad(frame: .zero)
            self.ramp = ramp
            ramp.selectedID = selectedStop ?? grade.stops.first?.id
            ramp.onSelect = { [weak self, weak ramp] in self?.selectedStop = ramp?.selectedID; self?.refreshMap() }
            ramp.onChange = { [weak self, weak ramp] stops in
                guard let self else { return }
                self.grade.stops = stops; self.selectedStop = ramp?.selectedID
                if case .gradient(let id) = self.picker.target, !stops.contains(where: { $0.id == id }) {
                    self.picker.dismiss()
                }
                self.publish()
            }
            addPage(ramp, frame: CGRect(x: 23, y: 151, width: 296, height: 60), key: true)
            let swatch = PhotoEditorSwatch(frame: .zero)
            self.swatch = swatch
            swatch.target = self; swatch.action = #selector(openGradientPicker)
            swatch.setAccessibilityLabel("Selected gradient stop color")
            addPage(swatch, frame: CGRect(x: 36, y: 125, width: 45, height: 27), key: true)
            let remove = PolaroidButton("Remove stop") { [weak ramp] in ramp?.remove() }
            removeStop = remove
            addPage(remove, frame: CGRect(x: 192, y: 125, width: 119, height: 27), key: true)
            let amount = PhotoEditorSlider("Amount", range: 0...1, value: grade.mapAmount, neutral: 0)
            amount.valueLabel = { "\(Int(($0 * 100).rounded()))%" }
            amount.onChange = { [weak self] value in self?.grade.mapAmount = value; self?.publish() }
            sliderValues.append(amount)
            addPage(amount, frame: CGRect(x: 28, y: 81, width: 286, height: 37), key: true)
        }
        refresh(); editorKeys(arrowKeys + pageKeys + footerKeys, in: color)
    }

    private func signedSlider(_ title: String) -> PhotoEditorSlider {
        let slider = PhotoEditorSlider(title, range: -1...1, value: 0, neutral: 0)
        slider.valueLabel = { value in
            let number = Int((value * 100).rounded())
            return number > 0 ? "+\(number)" : "\(number)"
        }
        return slider
    }

    private func refresh() {
        curve.curve = grade.curves[curve.channel]
        for (index, tab) in tabs.enumerated() { tab.state = index == curve.channel ? .on : .off }
        switch page {
        case .basic:
            for (slider, value) in zip(sliderValues, grade.basic) { slider.value = value }
        case .wheels:
            for (index, wheel) in wheelPads.enumerated() {
                wheel.offset = grade.wheels[index].offset
                sliderValues[index].value = grade.wheels[index].luminance
            }
        case .map:
            sliderValues.first?.value = grade.mapAmount
            refreshMap()
        }
    }

    private func refreshMap() {
        ramp?.stops = grade.stops
        ramp?.selectedID = selectedStop ?? grade.stops.first?.id
        if let stop = grade.stops.first(where: { $0.id == ramp?.selectedID }) {
            swatch?.pigment = stop.color.ink
            removeStop?.isEnabled = stop.position > 0 && stop.position < 1
        }
    }

    @objc private func openGradientPicker() {
        guard isEditable, let swatch, let stop = grade.stops.first(where: { $0.id == ramp?.selectedID }) else { return }
        picker.open(.gradient(stop.id), color: stop.color, beside: swatch)
    }

    func changeStop(_ id: UUID, to pigment: PhotoColor) {
        guard isEditable, let index = grade.stops.firstIndex(where: { $0.id == id }) else { return }
        guard grade.stops[index].color != pigment else { return }
        grade.stops[index].color = pigment
        if grade.mapAmount == 0 {
            grade.mapAmount = 1
            sliderValues.first?.value = 1
        }
        refreshMap(); publish()
    }
}
