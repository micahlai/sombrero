import AVKit
import CoreText
import PhotosUI
import SwiftUI
import PetCore
import UniformTypeIdentifiers

enum CardStyle {
    static let uiInk = UIColor(red: 0.33, green: 0.23, blue: 0.14, alpha: 1)
    static let ink = Color(uiColor: uiInk)
    static let mutedInk = ink.opacity(0.65)
    static let frameImage: UIImage? = {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Polaroid/polaroid-frame.png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }()

    private static let fontName: String? = {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("Fonts/MatchaStyle.otf"),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first,
              let name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return name
    }()

    static func font(_ size: CGFloat) -> UIFont {
        fontName.flatMap { UIFont(name: $0, size: size) } ?? .systemFont(ofSize: size)
    }

    static func swiftFont(_ size: CGFloat) -> Font { Font(font(size)) }
}

struct PaperLayout {
    // Same 500-point paper coordinates as the Mac's PolaroidCanvas.
    static let width: CGFloat = 500
    static let height: CGFloat = width * 1384 / 1140
    let scale: CGFloat

    var controls: CGRect { rect(0.09, 0.039, 0.817, 0.035) }
    var media: CGRect { rect(0.096, 0.085, 0.806, 0.599) }
    var writing: CGRect { rect(0.115, 0.722, 0.774, 0.151) }
    var status: CGRect { rect(0.119, 0.876, 0.766, 0.028) }
    var footer: CGRect { rect(0.115, 0.908, 0.774, 0.044) }

    var filters: CGRect {
        CGRect(x: media.minX, y: media.maxY, width: media.width, height: writing.minY - media.maxY)
    }

    private func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
        CGRect(x: x * Self.width, y: y * Self.height, width: width * Self.width, height: height * Self.height)
    }

    func put<V: View>(_ view: V, in rect: CGRect, alignment: Alignment = .center) -> some View {
        view.frame(width: rect.width * scale, height: rect.height * scale, alignment: alignment)
            .position(x: rect.midX * scale, y: rect.midY * scale)
    }

    func label(_ value: String, size: CGFloat = 12) -> some View {
        Text(value)
            .font(CardStyle.swiftFont(size * scale))
            .foregroundStyle(CardStyle.mutedInk)
            .lineLimit(1)
    }
}

private struct PolaroidCard<Content: View>: View {
    @ViewBuilder var content: (PaperLayout) -> Content

    var body: some View {
        GeometryReader { geometry in
            let scale = max(0.01, min(1, geometry.size.width / PaperLayout.width, geometry.size.height / PaperLayout.height))
            ZStack(alignment: .topLeading) {
                if let image = CardStyle.frameImage {
                    Image(uiImage: image).resizable().accessibilityHidden(true).allowsHitTesting(false)
                }
                content(PaperLayout(scale: scale))
            }
            .frame(width: PaperLayout.width * scale, height: PaperLayout.height * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 8)
    }
}

private struct PaperButton: View {
    @Environment(\.isEnabled) private var isEnabled
    enum Glyph: Shape {
        case close, remove, attachment, shutter, previous, next

        func path(in rect: CGRect) -> Path {
            let x = rect.midX, y = rect.midY
            var path = Path()
            switch self {
            case .close, .remove:
                let d = self == .close ? 4.0 : 3.5
                path.move(to: CGPoint(x: x - d, y: y - d))
                path.addLine(to: CGPoint(x: x + d, y: y + d))
                path.move(to: CGPoint(x: x - d, y: y + d))
                path.addLine(to: CGPoint(x: x + d, y: y - d))
                if self == .remove { path.addEllipse(in: CGRect(x: x - 8, y: y - 8, width: 16, height: 16)) }
            case .attachment:
                path.move(to: CGPoint(x: x + 4, y: y - 6))
                path.addCurve(to: CGPoint(x: x - 5, y: y + 5), control1: CGPoint(x: x - 5, y: y - 15),
                              control2: CGPoint(x: x - 13, y: y + 1))
                path.addCurve(to: CGPoint(x: x + 6, y: y + 2), control1: CGPoint(x: x + 1, y: y + 11),
                              control2: CGPoint(x: x + 10, y: y + 7))
                path.addLine(to: CGPoint(x: x - 1, y: y - 5))
                path.addCurve(to: CGPoint(x: x - 4, y: y - 2), control1: CGPoint(x: x - 5, y: y - 9),
                              control2: CGPoint(x: x - 8, y: y - 6))
                path.addLine(to: CGPoint(x: x + 1, y: y + 3))
            case .shutter:
                path.addEllipse(in: CGRect(x: x - 10, y: y - 9.5, width: 20, height: 19))
                path.addEllipse(in: CGRect(x: x - 6, y: y - 5.5, width: 12, height: 11))
            case .previous, .next:
                let d = self == .next ? 3.0 : -3.0
                path.move(to: CGPoint(x: x - d, y: y - 5))
                path.addLine(to: CGPoint(x: x + d, y: y))
                path.addLine(to: CGPoint(x: x - d, y: y + 5))
            }
            return path
        }
    }

    var title: String
    let scale: CGFloat
    var glyph: Glyph? = nil
    var filled = false
    var label: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let glyph {
                    glyph.stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                        .frame(width: 22, height: 22)
                        .scaleEffect(scale)
                        .accessibilityHidden(true)
                } else {
                    Text(title)
                        .font(CardStyle.swiftFont(14 * scale))
                        .italic(title == "I")
                        .underline(title == "U")
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if filled {
                    RoundedRectangle(cornerRadius: 7 * scale).fill(CardStyle.ink.opacity(0.07))
                        .padding(.horizontal, 3 * scale)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(CardStyle.ink.opacity(isEnabled ? 1 : 0.32))
        .accessibilityLabel(label ?? title)
    }
}

struct Composer: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var messages: MobileMessages
    var close: () -> Void

    @StateObject private var editor = CaptionEditor()
    @StateObject private var camera = MobileCamera()
    @State private var attachment: URL?
    @State private var photoFilters: CameraFilters?
    @State private var filteredPreview: UIImage?
    @State private var preparingSend = false
    @State private var sendTask: Task<Void, Never>?
    @State private var strokes: [PhotoStroke] = []
    @State private var pickingFile = false
    @State private var pickingLibrary = false
    @State private var librarySelection: PhotosPickerItem?
    @State private var loaded = false
    @State private var capturedTemporaries: Set<URL> = []
    @State private var drawing = false
    @State private var erasing = false
    @State private var ink = Color.red
    @State private var width = 6.0
    @State private var composeDate = Date.now

    var body: some View {
        PolaroidCard { paper in
            paper.put(
                PaperMedia {
                    Color.clear
                        .overlay { media(scale: paper.scale) }
                        .overlay(alignment: .top) {
                            if camera.isPreviewing {
                                cameraSettings(scale: paper.scale)
                                    .frame(height: max(38, 48 * paper.scale))
                            }
                        }
                },
                in: paper.media
            )
            paper.put(caption(scale: paper.scale), in: paper.writing, alignment: .topLeading)
            paper.put(controls(scale: paper.scale), in: paper.controls, alignment: .leading)
            if camera.isPreviewing || photoFilters != nil {
                paper.put(filters(scale: paper.scale), in: paper.filters)
            }
            paper.put(footer(paper), in: paper.footer, alignment: .leading)
            if busy {
                paper.put(paper.label(preparingSend ? "Preparing photo…" : messages.status, size: 11),
                          in: paper.status, alignment: .leading)
            }
        }
        .background {
            if #available(iOS 17.2, *) {
                HardwareShutter(enabled: canCapture && scenePhase == .active && !pickingFile
                                && !pickingLibrary && messages.error == nil, action: capturePhoto)
            }
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image, .movie]) { result in
            do { accept(try ImportedMedia.make(from: result.get()).url) }
            catch { messages.error = error.localizedDescription }
        }
        .photosPicker(isPresented: $pickingLibrary, selection: $librarySelection, matching: .any(of: [.images, .videos]))
        .task(id: librarySelection) {
            guard let librarySelection else { return }
            do {
                guard let item = try await librarySelection.loadTransferable(type: ImportedMedia.self) else {
                    throw MessageServiceError.unsupportedMedia
                }
                if Task.isCancelled { try? FileManager.default.removeItem(at: item.url); return }
                accept(item.url)
            } catch is CancellationError {} catch { messages.error = error.localizedDescription }
        }
        .task(id: previewRequest) { await updatePhotoPreview() }
        .onAppear {
            guard !loaded else { return }
            if let draft = messages.loadDraft() {
                editor.text = draft.body.mobileAttributedText
                attachment = draft.attachment
                photoFilters = draft.photoFilters
                strokes = draft.strokes
            }
            loaded = true
            camera.onCapture = { url, filters in accept(url, filters: filters) }
            camera.onError = { messages.error = $0 }
            if attachment == nil, messages.pendingSend == nil { camera.start() }
        }
        .onDisappear {
            sendTask?.cancel()
            camera.stop()
            let saved = !loaded || saveDraft()
            for url in capturedTemporaries where saved || url != attachment {
                try? FileManager.default.removeItem(at: url)
            }
        }
        .onChange(of: editor.text) { _, _ in saveDraft() }
        .onChange(of: strokes) { _, _ in saveDraft() }
        .messageError(messages)
    }

    private var busy: Bool { preparingSend || messages.pendingSend != nil }
    private var canCapture: Bool { camera.isPreviewing && camera.frame != nil && !camera.isCapturing && !busy }

    private func capturePhoto() {
        guard canCapture else { return }
        editor.endEditing()
        camera.capture()
    }

    private var hasDraft: Bool {
        attachment != nil || !editor.text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func controls(scale: CGFloat) -> some View {
        HStack(spacing: 4 * scale) {
            PaperButton(title: "Close", scale: scale, glyph: .close, action: close)
                .frame(width: 22 * scale)
            PaperButton(title: camera.isPreviewing ? "Stop" : attachment == nil ? "Camera" : "Retake", scale: scale) {
                editor.endEditing()
                if camera.isPreviewing { camera.stop() } else { camera.start() }
            }
            .frame(width: 57 * scale)
            .disabled(busy)

            Menu {
                Button("Photo Library") { pickingLibrary = true }
                Button("Choose File") { pickingFile = true }
            } label: {
                PaperButton.Glyph.attachment
                    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 22, height: 22)
                    .scaleEffect(scale)
                    .frame(width: 27 * scale, height: 28 * scale)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(CardStyle.ink)
            .disabled(busy)
            .accessibilityLabel("Attach photo or video")

            if attachment != nil {
                PaperButton(title: "Remove attachment", scale: scale, glyph: .remove) { setAttachment(nil) }
                    .frame(width: 25 * scale)
                    .disabled(busy)
            }

            if !camera.isPreviewing, let attachment, UIImage(contentsOfFile: attachment.path) != nil {
                PaperButton(title: drawing ? "Done" : "Draw", scale: scale) { drawing.toggle() }
                    .frame(width: 54 * scale)
                    .disabled(busy)
                if drawing {
                    ColorPicker("Pen color", selection: $ink, supportsOpacity: false)
                        .labelsHidden().frame(width: 30 * scale)
                        .onChange(of: ink) { _, _ in erasing = false }
                    Slider(value: $width, in: 1...24).accessibilityLabel("Pen size")
                        .frame(width: 57 * scale)
                    PaperButton(title: erasing ? "Pen" : "Eraser", scale: scale) { erasing.toggle() }
                        .frame(width: 53 * scale)
                    PaperButton(title: "Undo", scale: scale, label: "Undo last stroke") {
                        if !strokes.isEmpty { strokes.removeLast() }
                    }
                    .frame(width: 43 * scale)
                    .disabled(busy || strokes.isEmpty)
                }
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(height: max(26, 28 * scale))
    }

    private func cameraSettings(scale: CGFloat) -> some View {
        HStack(spacing: 0) {
            PaperButton(title: "Capture", scale: scale, glyph: .shutter, action: capturePhoto)
                .frame(width: 64 * scale)
                .disabled(!canCapture)
            HStack(spacing: 3 * scale) {
                ForEach(camera.lensOptions) { lens in
                    PaperButton(title: lens.title, scale: scale, filled: lens.id == camera.selectedLens,
                                label: "Lens \(lens.title)") {
                        camera.selectLens(lens)
                    }
                    .frame(width: max(31, 40 * scale))
                    .accessibilityAddTraits(lens.id == camera.selectedLens ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity)
            PaperButton(title: "Flip", scale: scale, label: "Flip camera", action: camera.flipCamera)
                .frame(width: 64 * scale)
                .disabled(!camera.canFlip)
        }
        .background(Color(red: 0.98, green: 0.92, blue: 0.78).opacity(0.88))
        .disabled(busy || camera.isCapturing || camera.lensOptions.isEmpty)
    }

    private func filters(scale: CGFloat) -> some View {
        let selected = camera.isPreviewing ? camera.filters : (photoFilters ?? CameraFilters())
        return HStack(spacing: 10 * scale) {
            FilterArrows(category: "Color", title: selected.color.rawValue, scale: scale) { stepFilter(\.color, by: $0) }
            FilterArrows(category: "Distortion", title: selected.distortion.rawValue, scale: scale) { stepFilter(\.distortion, by: $0) }
        }
        .frame(maxWidth: 348 * scale)
        .frame(maxWidth: .infinity, alignment: .center)
        .disabled(busy || camera.isCapturing)
    }

    private func stepFilter<Filter: CaseIterable & Equatable>(_ keyPath: WritableKeyPath<CameraFilters, Filter>, by offset: Int) {
        if camera.isPreviewing {
            camera.stepFilter(keyPath, by: offset)
        } else if var updated = photoFilters {
            updated.step(keyPath, by: offset)
            photoFilters = updated
            if updated.isEmpty { filteredPreview = nil }
            saveDraft()
        }
    }

    private struct PhotoPreviewRequest: Equatable {
        let source: URL
        let filters: CameraFilters
    }

    private var previewRequest: PhotoPreviewRequest? {
        guard let attachment, let photoFilters, !photoFilters.isEmpty else { return nil }
        return PhotoPreviewRequest(source: attachment, filters: photoFilters)
    }

    private func updatePhotoPreview() async {
        guard let request = previewRequest else { return }
        do {
            let image = try await CapturedPhotoRenderer.render(request.source, filters: request.filters, preview: true)
            try Task.checkCancellation()
            filteredPreview = UIImage(cgImage: image)
        } catch is CancellationError {} catch {
            guard !Task.isCancelled else { return }
            filteredPreview = nil
            messages.error = error.localizedDescription
        }
    }

    private func caption(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if editor.text.length == 0 {
                Text("Write a little note…")
                    .font(CardStyle.swiftFont(18 * scale))
                    .foregroundStyle(CardStyle.ink.opacity(0.42))
                    .padding(.leading, 6 * scale)
                    .padding(.top, 3 * scale)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            CaptionTextView(editor: editor, scale: scale, editable: !busy)
                .accessibilityLabel("Message text")
        }
    }

    private func footer(_ paper: PaperLayout) -> some View {
        let width = paper.footer.width
        let scale = paper.scale
        return HStack(spacing: 0) {
            paper.label(DateFormatter.localizedString(from: composeDate, dateStyle: .medium, timeStyle: .none))
                .frame(width: width * 0.48 * scale, alignment: .leading)
            HStack(spacing: scale) {
                PaperButton(title: "B", scale: scale, label: "Bold") { editor.toggle(.traitBold) }
                PaperButton(title: "I", scale: scale, label: "Italic") { editor.toggle(.traitItalic) }
                PaperButton(title: "U", scale: scale, label: "Underline", action: editor.toggleUnderline)
            }
            .frame(width: 71 * scale)
            .disabled(busy)
            Spacer(minLength: 0)
            PaperButton(title: messages.pendingSend != nil ? "Retry" : "Send", scale: scale, filled: true) {
                if messages.pendingSend != nil { Task { await messages.service.refresh() } } else { send() }
            }
            .frame(width: 64 * scale)
            .disabled(preparingSend || (messages.pendingSend == nil && (camera.isPreviewing || !hasDraft)))
        }
    }

    @ViewBuilder private func media(scale: CGFloat) -> some View {
        if camera.isPreviewing, let frame = camera.frame {
            Color.black.overlay {
                Image(decorative: frame, scale: 1).resizable().scaledToFill()
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityLabel("Camera preview")
        } else if camera.isPreviewing {
            PaperMediaLabel(title: "Camera preview", scale: scale)
        } else if let attachment {
            if let image = filteredPreview ?? UIImage(contentsOfFile: attachment.path) {
                DrawnPhoto(image: image, strokes: $strokes, isDrawing: drawing && !busy, erases: erasing,
                           color: UIColor(ink), width: width * scale)
            } else {
                DraftVideo(url: attachment)
            }
        } else {
            PaperMediaLabel(title: "Camera preview", scale: scale)
        }
    }

    private func accept(_ url: URL, filters: CameraFilters? = nil) {
        capturedTemporaries.insert(url)
        setAttachment(url, filters: filters)
    }

    private func setAttachment(_ url: URL?, filters: CameraFilters? = nil) {
        camera.stop()
        attachment = url
        photoFilters = filters
        filteredPreview = nil
        strokes = []
        drawing = false
        saveDraft()
    }

    @discardableResult
    private func saveDraft() -> Bool {
        guard loaded else { return true }
        return messages.saveDraft(body: RichMessageBody(mobileText: editor.text), attachment: attachment,
                                  strokes: strokes, photoFilters: photoFilters)
    }

    private func send() {
        guard !busy else { return }
        let body = RichMessageBody(mobileText: editor.text)
        let source = attachment
        let filters = photoFilters
        let drawing = strokes
        preparingSend = true
        sendTask = Task {
            defer { preparingSend = false }
            do {
                var rendered: URL?
                defer { if let rendered { try? FileManager.default.removeItem(at: rendered) } }
                if let source {
                    if let filters, !filters.isEmpty {
                        let image = try await CapturedPhotoRenderer.render(source, filters: filters)
                        try Task.checkCancellation()
                        rendered = try DrawnPhoto.flatten(UIImage(cgImage: image), strokes: drawing)
                    } else if !drawing.isEmpty, let image = UIImage(contentsOfFile: source.path) {
                        rendered = try DrawnPhoto.flatten(image, strokes: drawing)
                    }
                }
                try Task.checkCancellation()
                if messages.send(body: body, attachment: rendered ?? source) {
                    loaded = false
                    editor.endEditing()
                }
            } catch is CancellationError {} catch {
                if !Task.isCancelled { messages.error = error.localizedDescription }
            }
        }
    }
}

@available(iOS 17.2, *)
private struct HardwareShutter: UIViewRepresentable {
    let enabled: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.addInteraction(context.coordinator.interaction)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.action = action
        context.coordinator.interaction.isEnabled = enabled
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var action: (() -> Void)?
        lazy var interaction = AVCaptureEventInteraction { [weak self] event in
            if event.phase == .ended { self?.action?() }
        }
    }
}

private struct PaperMedia<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Color.clear
            .overlay { content }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
    }
}

private struct PaperMediaLabel: View {
    let title: String
    let scale: CGFloat

    var body: some View {
        Text(title).font(CardStyle.swiftFont(16 * scale))
            .foregroundStyle(CardStyle.mutedInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .allowsHitTesting(false)
    }
}

private struct DraftVideo: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .task(id: url) { player = AVPlayer(url: url) }
            .onDisappear { player?.pause() }
    }
}

private struct FilterArrows: View {
    let category: String
    let title: String
    let scale: CGFloat
    var step: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow(-1)
            Text(title)
                .font(CardStyle.swiftFont(10.5 * scale))
                .foregroundStyle(CardStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("\(category) filter: \(title)")
                .allowsHitTesting(false)
            arrow(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func arrow(_ step: Int) -> some View {
        PaperButton(title: "\(step < 0 ? "Previous" : "Next") \(category.lowercased()) filter", scale: scale,
                    glyph: step < 0 ? .previous : .next) { self.step(step) }
            .frame(width: max(28, 36 * scale), height: max(28, 32 * scale))
    }
}

struct Inbox: View {
    @ObservedObject var messages: MobileMessages
    @ObservedObject var favorites: WidgetFavorites
    var close: () -> Void
    @State private var selectedID: String?
    @State private var gallery = false

    var body: some View {
        GeometryReader { geometry in
            let galleryHeight = max(1, min(geometry.size.height * 0.57,
                                           (geometry.size.width - 16) / MessageGallery.aspectRatio))
            VStack(spacing: 4) {
                viewer
                    .frame(maxHeight: gallery ? max(1, geometry.size.height - galleryHeight - 4) : nil)
                if gallery {
                    MessageGallery(messages: messages.history,
                                   attachmentURL: messages.service.attachmentURL(for:),
                                   select: { selectedID = $0.id },
                                   close: { gallery = false },
                                   favoriteIDs: favorites.ids,
                                   toggleFavorite: { message in
                                       Task {
                                           do { try await favorites.toggle(message, service: messages.service) }
                                           catch { messages.error = error.localizedDescription }
                                       }
                                   })
                        .frame(width: galleryHeight * MessageGallery.aspectRatio, height: galleryHeight)
                        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onChange(of: messages.history, initial: true) { _, history in
            if !history.contains(where: { $0.id == selectedID }) {
                selectedID = history.first { !messages.isSent($0) && $0.readAt == nil }?.id ?? history.last?.id
            }
        }
        .messageError(messages)
    }

    private var viewer: some View {
        Group {
            if let selectedID, let index = messages.history.firstIndex(where: { $0.id == selectedID }) {
                let message = messages.history[index]
                ReceivedMessage(messages: messages, message: message,
                                navigation: InboxNavigation(index: index, count: messages.history.count, select: select),
                                actions: inboxActions, close: close)
                    .id(message.id)
            } else {
                PolaroidCard { paper in
                    inboxActions(paper)
                    paper.put(PaperButton(title: "Close", scale: paper.scale, glyph: .close, action: close),
                              in: CGRect(x: paper.controls.minX, y: paper.controls.minY, width: 22, height: max(28, paper.controls.height)))
                    paper.put(PaperMediaLabel(title: "A message will appear here when it arrives.", scale: paper.scale), in: paper.media)
                    paper.put(PaperButton(title: "Close", scale: paper.scale, action: close),
                              in: CGRect(x: paper.footer.maxX - 62, y: paper.footer.minY, width: 64, height: paper.footer.height))
                }
            }
        }
    }

    private func inboxActions(_ paper: PaperLayout) -> some View {
        paper.put(PaperButton(title: "Gallery", scale: paper.scale) { gallery = true }.disabled(gallery),
                  in: CGRect(x: paper.controls.maxX - 58, y: paper.controls.minY,
                             width: 58, height: max(28, paper.controls.height)))
    }

    private func select(_ index: Int) {
        if messages.history.indices.contains(index) { selectedID = messages.history[index].id }
    }
}

struct InboxNavigation {
    let index: Int
    let count: Int
    let select: (Int) -> Void
}

struct ReceivedMessage<Actions: View>: View {
    @ObservedObject var messages: MobileMessages
    let message: ChatMessage
    var navigation: InboxNavigation? = nil
    let actions: (PaperLayout) -> Actions
    let close: () -> Void

    @State private var photo: UIImage?
    @State private var player: AVPlayer?
    @State private var loadError: String?
    @State private var retry = 0

    var body: some View {
        PolaroidCard { paper in
            actions(paper)
            paper.put(PaperMedia { media(scale: paper.scale) }, in: paper.media)
            let size = CGSize(width: paper.writing.width * paper.scale, height: paper.writing.height * paper.scale)
            paper.put(PolaroidMessageText(message: message.body, scale: paper.scale, size: size), in: paper.writing)
            paper.put(PaperButton(title: "Close", scale: paper.scale, glyph: .close, action: close),
                      in: CGRect(x: paper.controls.minX, y: paper.controls.minY, width: 22, height: max(28, paper.controls.height)))
            if let navigation, navigation.count > 1 {
                paper.put(paging(navigation, paper: paper),
                          in: CGRect(x: paper.controls.midX - 75, y: paper.controls.minY, width: 150, height: max(28, paper.controls.height)))
            }
            if let loadError {
                paper.put(PaperButton(title: "Retry", scale: paper.scale) { retry += 1 },
                          in: CGRect(x: paper.media.midX - 25, y: paper.media.maxY - 34, width: 50, height: 28))
                paper.put(paper.label(loadError, size: 11), in: paper.status, alignment: .leading)
            }
            paper.put(footer(paper), in: paper.footer, alignment: .leading)
        }
        .task(id: retry) { await load() }
        .onDisappear { player?.pause() }
    }

    private func paging(_ navigation: InboxNavigation, paper: PaperLayout) -> some View {
        HStack(spacing: 0) {
            PaperButton(title: "Older message", scale: paper.scale, glyph: .previous) { navigation.select(navigation.index - 1) }
                .frame(width: 24 * paper.scale)
                .disabled(navigation.index == 0)
            paper.label("\(navigation.index + 1) / \(navigation.count)")
                .frame(maxWidth: .infinity)
            PaperButton(title: "Newer message", scale: paper.scale, glyph: .next) { navigation.select(navigation.index + 1) }
                .frame(width: 24 * paper.scale)
                .disabled(navigation.index + 1 == navigation.count)
        }
    }

    private func footer(_ paper: PaperLayout) -> some View {
        let sent = messages.isSent(message)
        let sender = message.displaySenderName ?? (sent ? "You" : "Your person")
        let receipt = sent ? (message.readAt == nil ? " · Sent" : " · Read") : ""
        return HStack(spacing: 4 * paper.scale) {
            paper.label(sender + receipt, size: 11)
            paper.label(DateFormatter.localizedString(from: message.createdAt, dateStyle: .medium, timeStyle: .short), size: 11)
                .layoutPriority(1)
            Spacer(minLength: 0)
            PaperButton(title: "Close", scale: paper.scale, action: close)
                .frame(width: 64 * paper.scale)
        }
    }

    @ViewBuilder private func media(scale: CGFloat) -> some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill()
                .allowsHitTesting(false)
                .accessibilityLabel("Message photo")
        } else if let player {
            VideoPlayer(player: player)
        } else if loadError != nil {
            PaperMediaLabel(title: "Attachment unavailable", scale: scale)
        } else if message.attachment != nil {
            PaperMediaLabel(title: "Loading attachment…", scale: scale)
        }
    }

    private func load() async {
        loadError = nil
        do {
            if let url = try await messages.service.attachmentURL(for: message) {
                try Task.checkCancellation()
                if message.attachment?.isVideo == true {
                    let asset = AVURLAsset(url: url)
                    guard try await asset.load(.isPlayable) else { throw CocoaError(.fileReadCorruptFile) }
                    let item = AVPlayerItem(asset: asset)
                    player = AVPlayer(playerItem: item)
                    while item.status == .unknown {
                        try await Task.sleep(for: .milliseconds(80))
                    }
                    guard item.status == .readyToPlay else { throw item.error ?? CocoaError(.fileReadCorruptFile) }
                } else {
                    guard let decoded = UIImage(contentsOfFile: url.path) else { throw CocoaError(.fileReadCorruptFile) }
                    photo = decoded
                }
            }
            await Task.yield()
            try Task.checkCancellation()
            messages.markRead(message)
        } catch is CancellationError {} catch {
            player = nil
            loadError = error.localizedDescription
        }
    }
}
