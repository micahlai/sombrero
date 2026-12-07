import AVKit
import CoreText
import PhotosUI
import SwiftUI
import PetCore
import UniformTypeIdentifiers

enum CardStyle {
    static let ink = Color(red: 0.16, green: 0.14, blue: 0.11)
    static let paper = Color(red: 0.99, green: 0.98, blue: 0.95)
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

struct MessageCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .padding(16)
        .frame(maxWidth: 420)
        .background(CardStyle.paper)
        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.13)) }
        .shadow(color: .black.opacity(0.12), radius: 13, x: 1, y: 5)
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .foregroundStyle(CardStyle.ink)
    }
}

struct Composer: View {
    @ObservedObject var messages: MobileMessages
    var close: () -> Void

    @StateObject private var editor = CaptionEditor()
    @StateObject private var camera = MobileCamera()
    @State private var attachment: URL?
    @State private var strokes: [PhotoStroke] = []
    @State private var pickingFile = false
    @State private var librarySelection: PhotosPickerItem?
    @State private var loaded = false
    @State private var capturedTemporaries: Set<URL> = []
    @State private var drawing = false
    @State private var erasing = false
    @State private var ink = Color.red
    @State private var width = 6.0

    var body: some View {
        MessageCard {
            VStack(spacing: 10) {
                HStack {
                    Text("Send message").font(CardStyle.swiftFont(20)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Close", action: close)
                }
                if camera.isPreviewing {
                    cameraPicker
                }
                CaptionTextView(editor: editor)
                    .frame(height: 83)
                    .background(.white.opacity(0.7))
                    .accessibilityLabel("Message text")
                HStack(spacing: 16) {
                    Button("B") { editor.toggle(.traitBold) }.bold().accessibilityLabel("Bold")
                    Button("I") { editor.toggle(.traitItalic) }.italic().accessibilityLabel("Italic")
                    Button("U") { editor.toggleUnderline() }.underline().accessibilityLabel("Underline")
                    Spacer()
                    PhotosPicker(selection: $librarySelection, matching: .any(of: [.images, .videos])) {
                        Image(systemName: "photo.on.rectangle")
                    }.accessibilityLabel("Photo library")
                    Button { pickingFile = true } label: { Image(systemName: "paperclip") }.accessibilityLabel("Attach file")
                    Button {
                        if camera.isPreviewing { camera.stop() } else { camera.start() }
                    } label: {
                        Image(systemName: camera.isPreviewing ? "camera.fill" : "camera")
                    }.accessibilityLabel(camera.isPreviewing ? "Close camera" : "Open camera")
                }
                if camera.isPreviewing {
                    HStack(spacing: 0) {
                        FilterArrows(label: "Color", options: CameraColorFilter.allCases, selection: $camera.filters.color)
                        FilterArrows(label: "Distortion", options: CameraDistortionFilter.allCases, selection: $camera.filters.distortion)
                    }
                    PhotoWell {
                        if let frame = camera.frame {
                            Image(decorative: frame, scale: 1).resizable().scaledToFill()
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    Button("Capture") { camera.capture() }
                        .disabled(camera.frame == nil || camera.isCapturing)
                } else if let attachment {
                    attachmentPreview(attachment)
                    HStack {
                        if UIImage(contentsOfFile: attachment.path) != nil {
                            Button(drawing ? "Done drawing" : "Draw") { drawing.toggle() }
                        }
                        Spacer()
                        Button("Remove", role: .destructive) { setAttachment(nil) }
                    }
                    if drawing {
                        HStack {
                            ColorPicker("Ink", selection: $ink, supportsOpacity: false).labelsHidden()
                            Slider(value: $width, in: 2...16).accessibilityLabel("Stroke width")
                            Button(erasing ? "Pen" : "Eraser") { erasing.toggle() }
                            Button("Undo") { if !strokes.isEmpty { strokes.removeLast() } }.disabled(strokes.isEmpty)
                        }
                    }
                }
                HStack {
                    if messages.pendingSend != nil {
                        Text(messages.status).font(.caption)
                        Button("Retry") { Task { await messages.service.refresh() } }
                    }
                    Spacer()
                    Button(messages.pendingSend == nil ? "Send" : "Sending…", action: send)
                        .buttonStyle(.borderedProminent)
                        .tint(CardStyle.ink)
                        .disabled(messages.pendingSend != nil || camera.isPreviewing ||
                            (editor.text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachment == nil))
                }
            }
            .font(CardStyle.swiftFont(16))
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.image, .movie]) { result in
            do { accept(try ImportedMedia.make(from: result.get()).url) }
            catch { messages.error = error.localizedDescription }
        }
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
        .onAppear {
            guard !loaded else { return }
            if let draft = messages.loadDraft() {
                editor.text = draft.body.mobileAttributedText
                attachment = draft.attachment
                strokes = draft.strokes
            }
            loaded = true
            camera.onCapture = accept
            camera.onError = { messages.error = $0 }
        }
        .onDisappear {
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

    private var cameraPicker: some View {
        Picker("Camera", selection: $camera.selection) {
            ForEach(camera.devices, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
        }
        .pickerStyle(.menu)
        .disabled(camera.isCapturing)
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.7))
        .onChange(of: camera.selection) { _, _ in camera.switchCamera() }
    }

    @ViewBuilder private func attachmentPreview(_ url: URL) -> some View {
        if let image = UIImage(contentsOfFile: url.path) {
            PhotoWell {
                DrawnPhoto(image: image, strokes: $strokes, isDrawing: drawing, erases: erasing,
                           color: UIColor(ink), width: width)
            }
        } else {
            Label(url.pathExtension.uppercased() + " video attached", systemImage: "video")
                .frame(maxWidth: .infinity, minHeight: 48)
        }
    }

    private func accept(_ url: URL) {
        capturedTemporaries.insert(url)
        setAttachment(url)
    }

    private func setAttachment(_ url: URL?) {
        camera.stop()
        attachment = url
        strokes = []
        drawing = false
        saveDraft()
    }

    @discardableResult
    private func saveDraft() -> Bool {
        guard loaded else { return true }
        return messages.saveDraft(body: RichMessageBody(mobileText: editor.text), attachment: attachment, strokes: strokes)
    }

    private func send() {
        do {
            let drawn = try attachment.flatMap { url -> URL? in
                guard !strokes.isEmpty, let image = UIImage(contentsOfFile: url.path) else { return nil }
                return try DrawnPhoto.flatten(image, strokes: strokes)
            }
            defer { if let drawn { try? FileManager.default.removeItem(at: drawn) } }
            if messages.send(body: RichMessageBody(mobileText: editor.text), attachment: drawn ?? attachment) {
                loaded = false
                editor.endEditing()
            }
        } catch { messages.error = error.localizedDescription }
    }
}

struct PhotoWell<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Color.black.aspectRatio(1.26, contentMode: .fit)
            .overlay { content }
            .clipped()
            .padding(5)
            .background {
                if let frame = CardStyle.frameImage {
                    Image(uiImage: frame).resizable()
                } else {
                    Color.white
                }
            }
            .accessibilityElement(children: .contain)
    }
}

private struct FilterArrows<Option: RawRepresentable & Hashable>: View where Option.RawValue == String {
    var label: String
    var options: [Option]
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 4) {
            Button { step(-1) } label: { Image(systemName: "chevron.left").padding(5) }
                .accessibilityLabel("Previous \(label.lowercased()) filter")
            Text(selection.rawValue).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                .accessibilityLabel("\(label) filter: \(selection.rawValue)")
            Button { step(1) } label: { Image(systemName: "chevron.right").padding(5) }
                .accessibilityLabel("Next \(label.lowercased()) filter")
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.plain)
    }

    private func step(_ offset: Int) {
        guard let index = options.firstIndex(of: selection) else { return }
        selection = options[(index + offset + options.count) % options.count]
    }
}

struct Inbox: View {
    @ObservedObject var messages: MobileMessages
    var close: () -> Void
    @State private var selection: String?

    private var selectedIndex: Int? {
        messages.history.firstIndex { $0.id == selection }
    }

    var body: some View {
        MessageCard {
            VStack(spacing: 12) {
                HStack {
                    Text("Messages").font(CardStyle.swiftFont(20)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Close", action: close)
                }
                if let index = selectedIndex {
                    let message = messages.history[index]
                    ReceivedMessage(messages: messages, message: message).id(message.id)
                    HStack {
                        Button { select(index - 1) } label: { Image(systemName: "chevron.left") }
                            .disabled(index == 0).accessibilityLabel("Older message")
                        Spacer()
                        Menu("\(index + 1) of \(messages.history.count)") {
                            ForEach(messages.history.reversed()) { entry in
                                Button {
                                    selection = entry.id
                                } label: {
                                    Text("\(entry.displaySenderName ?? "Your person") · \(entry.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                }
                            }
                        }
                        Spacer()
                        Button { select(index + 1) } label: { Image(systemName: "chevron.right") }
                            .disabled(index + 1 == messages.history.count).accessibilityLabel("Newer message")
                    }
                    .buttonStyle(.borderless)
                } else {
                    Text("No messages yet").padding(.vertical, 20)
                }
            }
            .font(CardStyle.swiftFont(17))
        }
        .onChange(of: messages.history, initial: true) { _, history in
            if !history.contains(where: { $0.id == selection }) {
                selection = history.first { !messages.isSent($0) && $0.readAt == nil }?.id ?? history.last?.id
            }
        }
        .messageError(messages)
    }

    private func select(_ index: Int) {
        if messages.history.indices.contains(index) { selection = messages.history[index].id }
    }
}

private struct ReceivedMessage: View {
    @ObservedObject var messages: MobileMessages
    let message: ChatMessage
    @State private var photo: UIImage?
    @State private var player: AVPlayer?
    @State private var loadError: String?
    @State private var retry = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !message.body.plainText.isEmpty {
                Text((try? AttributedString(message.body.mobileAttributedText, including: \.uiKit))
                     ?? AttributedString(message.body.plainText))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if message.attachment != nil {
                PhotoWell {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill()
                    } else if let player {
                        VideoPlayer(player: player).aspectRatio(1.26, contentMode: .fit)
                    } else if let loadError {
                        VStack {
                            Text(loadError).multilineTextAlignment(.center)
                            Button("Retry") { retry += 1 }
                        }.foregroundStyle(.white).padding()
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            let sender = message.displaySenderName ?? (messages.isSent(message) ? "You" : "Your person")
            let receipt = messages.isSent(message) ? (message.readAt == nil ? " · Sent" : " · Read") : ""
            Text("From \(sender)\(receipt)")
            Text(message.createdAt.formatted(date: .abbreviated, time: .shortened))
                .foregroundStyle(.secondary).font(.caption)
        }
        .task(id: retry) { await load() }
        .onDisappear { player?.pause() }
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

struct BiblePanel: View {
    let verse: BibleVerse?
    var close: () -> Void

    var body: some View {
        MessageCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(verse?.reference ?? "Today’s passage").font(CardStyle.swiftFont(20))
                    Spacer()
                    Button("Close", action: close)
                }
                if let verse { Text(verse.text).font(CardStyle.swiftFont(19)).textSelection(.enabled) }
            }
        }
    }
}
