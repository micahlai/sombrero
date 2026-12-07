import Combine
import SwiftUI
import PetCore
import UniformTypeIdentifiers
import CoreTransferable

@MainActor
final class MobileMessages: ObservableObject {
    let service = MessageService()
    let widgetFavorites = WidgetFavorites()
    @Published private(set) var connected = false
    @Published private(set) var history: [ChatMessage] = []
    @Published private(set) var unreadCount = 0
    @Published private(set) var status = ""
    @Published private(set) var pendingSend: String?
    @Published private(set) var lastAcknowledged: String?
    @Published var error: String?
    private var draftStore: MessageDraftStore?
    private let photoAlbum = MessagePhotoAlbum()
    private var photoSaveTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var active = false

    private static let serverKey = "messageServer"
    private static let setupKey = "messageSetupCode"

    init() {
        service.onChange = { [weak self] in self?.update() }
        update()
    }

    func start() {
        active = true
        applyConnectionSettings()
        service.start()
        savePhotos()
    }

    func stop() {
        active = false
        service.stop()
    }

    private func applyConnectionSettings() {
        let defaults = UserDefaults.standard
        guard connectionTask == nil,
              let key = defaults.string(forKey: Self.setupKey),
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let server = defaults.string(forKey: Self.serverKey) ?? service.configuration?.serverURL.absoluteString ?? ""
        // Settings hands off the credential through preferences. MessageService stores the
        // validated device credential in Keychain, so clear the temporary input on handoff.
        defaults.removeObject(forKey: Self.setupKey)
        connectionTask = Task {
            await connect(server: server, key: key)
            connectionTask = nil
            if !active { service.stop() }
        }
    }

    private func savePhotos() {
        let resave = photoAlbum.resaveRequested
        guard active, (photoAlbum.isEnabled || resave), photoSaveTask == nil,
              let configuration = service.configuration else { return }
        let pending = history.filter { message in
            guard let attachment = message.attachment else { return false }
            if resave, !attachment.isVideo { return true }
            return photoAlbum.isEnabled && photoAlbum.needsSave(attachment.id)
        }
        guard !pending.isEmpty else {
            if resave, service.connectionStatus == "Connected" { photoAlbum.finishResave() }
            return
        }
        photoSaveTask = Task {
            defer { photoSaveTask = nil }
            guard await photoAlbum.authorize(), active, service.configuration == configuration else { return }
            let filenames = Set(pending.compactMap { message -> String? in
                guard resave, let attachment = message.attachment, !attachment.isVideo else { return nil }
                return "\(attachment.id).\(attachment.fileExtension)"
            })
            let existing = await Task.detached(priority: .utility) { [photoAlbum] in
                filenames.isEmpty ? [:] : photoAlbum.existingPhotos(named: filenames)
            }.value
            var resaved: Set<String> = []
            for message in pending {
                guard active, service.configuration == configuration else { return }
                guard let attachment = message.attachment else { continue }
                let manual = resave && !attachment.isVideo
                guard manual ? photoAlbum.resaveRequested : photoAlbum.isEnabled && photoAlbum.needsSave(attachment.id) else { continue }
                let filename = "\(attachment.id).\(attachment.fileExtension)"
                if manual, resaved.contains(filename) { continue }
                do {
                    if manual, let copy = existing[filename] {
                        try await photoAlbum.restore(copy, id: attachment.id)
                    } else {
                        guard let url = try await service.attachmentURL(for: message),
                              active, service.configuration == configuration,
                              !manual || photoAlbum.resaveRequested else { continue }
                        try await photoAlbum.save(url, id: attachment.id, isVideo: attachment.isVideo,
                                                  creationDate: message.createdAt, resave: manual)
                    }
                    if manual { resaved.insert(filename) }
                } catch {
                    // The next sync can try attachments whose Photos transaction failed.
                    continue
                }
            }
            if resave, active, photoAlbum.resaveRequested, service.configuration == configuration {
                let currentPhotos = Set(history.compactMap { message -> String? in
                    guard let attachment = message.attachment, !attachment.isVideo else { return nil }
                    return "\(attachment.id).\(attachment.fileExtension)"
                })
                if currentPhotos.isSubset(of: resaved) { photoAlbum.finishResave() }
            }
        }
    }

    private func connect(server: String, key: String) async {
        do {
            let enteredServer = server.trimmingCharacters(in: .whitespacesAndNewlines)
            let enteredKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            let fields = (try? JSONDecoder().decode(ConnectionPaste.self, from: Data(enteredKey.utf8)))
            guard let url = URL(string: fields?.server ?? fields?.baseURL ?? enteredServer) else {
                throw MessageServiceError.invalidConfiguration
            }
            try await service.configure(serverURL: url, token: fields?.setupCode ?? fields?.token ?? enteredKey)
        } catch {
            self.error = "Message setup failed. Check the server and re-enter the setup code in Settings. \(error.localizedDescription)"
        }
    }

    func loadDraft() -> MessageDraft? {
        draftStore = service.configuration.map { config in
            MessageDraftStore(profile: "\(config.serverURL.absoluteString)|\(config.pairID)|\(config.deviceID)")
        }
        do { return try draftStore?.load() }
        catch { self.error = error.localizedDescription; return nil }
    }

    @discardableResult
    func saveDraft(body: RichMessageBody, attachment: URL?, strokes: [PhotoStroke], photoFilters: CameraFilters?) -> Bool {
        guard pendingSend == nil else { return false }
        do {
            try draftStore?.save(body: body, attachment: attachment, strokes: strokes, photoFilters: photoFilters)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func send(body: RichMessageBody, attachment: URL?) -> Bool {
        guard pendingSend == nil else { return false }
        do {
            let id = try service.enqueue(body: body, attachment: attachment)
            lastAcknowledged = nil
            pendingSend = id
            draftStore?.clear()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func isSent(_ message: ChatMessage) -> Bool {
        message.senderID == service.configuration?.deviceID
    }

    func markRead(_ message: ChatMessage) {
        guard message.recipientID == service.configuration?.deviceID,
              let incoming = history.first(where: { $0.id == message.id && $0.readAt == nil }) else { return }
        do { try service.markRead(incoming) }
        catch { self.error = error.localizedDescription }
    }

    private func update() {
        connected = service.configuration != nil
        history = service.messages
        unreadCount = service.unreadIncomingCount
        status = service.lastError ?? service.connectionStatus
        try? widgetFavorites.useProfile(service.configuration)
        if let id = pendingSend,
           history.contains(where: { $0.clientRequestID == id && isSent($0) }) {
            pendingSend = nil
            lastAcknowledged = id
        }
        savePhotos()
    }

    private struct ConnectionPaste: Decodable {
        let server: String?
        let baseURL: String?
        let setupCode: String?
        let token: String?
    }
}

struct ImportedMedia: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { try make(from: $0.file) }
        FileRepresentation(importedContentType: .movie) { try make(from: $0.file) }
    }

    static func make(from source: URL) throws -> ImportedMedia {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let type = try MessageService.mediaType(of: source)
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let maximum = type.hasPrefix("video/") ? MessageMediaTypes.maximumVideoBytes : MessageMediaTypes.maximumImageBytes
        guard size > 0, size <= maximum else { throw MessageServiceError.mediaTooLarge }
        let target = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension(source.pathExtension.lowercased())
        try FileManager.default.copyItem(at: source, to: target)
        return ImportedMedia(url: target)
    }
}

extension View {
    func messageError(_ messages: MobileMessages) -> some View {
        alert("Sombrero", isPresented: Binding(get: { messages.error != nil }, set: { if !$0 { messages.error = nil } })) {
            Button("OK") { messages.error = nil }
        } message: {
            Text(messages.error ?? "")
        }
    }
}
