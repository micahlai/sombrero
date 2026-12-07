import Combine
import SwiftUI
import PetCore
import UniformTypeIdentifiers
import CoreTransferable

@MainActor
final class MobileMessages: ObservableObject {
    let service = MessageService()
    @Published private(set) var connected = false
    @Published private(set) var history: [ChatMessage] = []
    @Published private(set) var outbox: [OutgoingMessage] = []
    @Published private(set) var unreadCount = 0
    @Published private(set) var status = ""
    @Published private(set) var pendingSend: String?
    @Published private(set) var lastAcknowledged: String?
    @Published var error: String?
    private var draftStore: MessageDraftStore?

    init() {
        service.onChange = { [weak self] in self?.update() }
        update()
    }

    func start() { service.start() }
    func stop() { service.stop() }

    func connect(server: String, key: String) async -> Bool {
        do {
            let enteredServer = server.trimmingCharacters(in: .whitespacesAndNewlines)
            let enteredKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            let fields = (try? JSONDecoder().decode(ConnectionPaste.self, from: Data(enteredKey.utf8)))
            guard let url = URL(string: fields?.server ?? fields?.baseURL ?? enteredServer) else {
                throw MessageServiceError.invalidConfiguration
            }
            try await service.configure(serverURL: url, token: fields?.setupCode ?? fields?.token ?? enteredKey)
            return true
        } catch {
            self.error = error.localizedDescription
            return false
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
    func saveDraft(body: RichMessageBody, attachment: URL?, strokes: [PhotoStroke]) -> Bool {
        guard pendingSend == nil else { return false }
        do {
            try draftStore?.save(body: body, attachment: attachment, strokes: strokes)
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

    func discard(_ id: String) {
        do {
            try service.discardOutgoing(id: id)
            if pendingSend == id { pendingSend = nil }
        } catch { self.error = error.localizedDescription }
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
        outbox = service.outbox
        if let id = pendingSend,
           history.contains(where: { $0.clientRequestID == id && isSent($0) }) {
            pendingSend = nil
            lastAcknowledged = id
        }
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

struct MessageConnection: View {
    @ObservedObject var messages: MobileMessages
    @Environment(\.dismiss) private var dismiss
    @State private var server = ""
    @State private var key = ""
    @State private var connecting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Sombrero server") {
                    TextField("https://", text: $server)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Setup code or device key", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(connecting ? "Connecting…" : "Connect") {
                        connecting = true
                        Task {
                            if await messages.connect(server: server, key: key) { dismiss() }
                            connecting = false
                        }
                    }
                    .disabled(connecting || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if messages.connected { Text(messages.status) }
            }
            .navigationTitle("Message connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onAppear { server = messages.service.configuration?.serverURL.absoluteString ?? "" }
            .messageError(messages)
        }
    }
}

struct Outbox: View {
    @ObservedObject var messages: MobileMessages
    @Environment(\.dismiss) private var dismiss
    @State private var removing: String?

    var body: some View {
        NavigationStack {
            List {
                if messages.outbox.isEmpty { Text("No queued messages") }
                ForEach(messages.outbox, id: \.id) { item in
                    HStack {
                        Text(item.body.plainText.isEmpty ? "Attachment" : item.body.plainText)
                            .lineLimit(2)
                        Spacer()
                        Button("Remove", role: .destructive) { removing = item.id }
                            .buttonStyle(.borderless)
                    }
                }
                Text(messages.status)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("Outbox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Retry") { Task { await messages.service.refresh() } }.disabled(messages.outbox.isEmpty)
                }
            }
            .confirmationDialog("Remove queued message?", isPresented: Binding(
                get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { if let removing { messages.discard(removing) }; removing = nil }
                }
            .messageError(messages)
        }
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
