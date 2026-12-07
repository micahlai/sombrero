import Combine
import ImageIO
import PetCore
import UIKit
import WidgetKit

@MainActor
final class WidgetFavorites: ObservableObject {
    @Published private(set) var ids: Set<String> = []
    private var selection = WidgetPhotoLibrary.Selection()
    private var prepared = false
    private var pending: [String: UUID] = [:]

    func useProfile(_ configuration: MessageConfiguration?) throws {
        guard let directory = WidgetPhotoLibrary.directory else { return }
        let profile = configuration.map {
            MessageStore.digest(Data("\($0.serverURL.absoluteString)|\($0.pairID)|\($0.deviceID)".utf8))
        }
        if !prepared {
            selection = try WidgetPhotoLibrary.load(from: directory)
            ids = Set(selection.photos.map(\.messageID))
            prepared = true
        }
        guard selection.profile != profile else { return }
        pending.removeAll()
        try commit(.init(profile: profile), to: directory)
    }

    func toggle(_ message: ChatMessage, service: MessageService) async throws {
        guard message.attachment?.isVideo == false,
              let directory = WidgetPhotoLibrary.directory else { throw FavoriteError.unavailable }
        guard let config = service.configuration, message.belongs(to: config.identity) else { return }
        try useProfile(config)
        if let existing = selection.photos.first(where: { $0.messageID == message.id }) {
            var updated = selection
            updated.photos.removeAll { $0.messageID == existing.messageID }
            try commit(updated, to: directory)
            return
        }

        if pending.removeValue(forKey: message.id) != nil { return }
        let request = UUID()
        pending[message.id] = request
        defer { if pending[message.id] == request { pending.removeValue(forKey: message.id) } }
        guard let source = try await service.attachmentURL(for: message),
              pending[message.id] == request, service.configuration == config else { return }
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(image, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1024
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.9) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let photo = WidgetPhotoLibrary.Photo(messageID: message.id, fileID: UUID())
        let url = WidgetPhotoLibrary.url(for: photo, in: directory)
        try jpeg.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var updated = selection
        updated.photos.insert(photo, at: 0)
        do { try commit(updated, to: directory) }
        catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private func commit(_ value: WidgetPhotoLibrary.Selection, to directory: URL) throws {
        var updated = value
        updated.changedAt = .now
        try WidgetPhotoLibrary.save(updated, to: directory)
        let remaining = Set(updated.photos.map(\.fileID))
        for photo in selection.photos where !remaining.contains(photo.fileID) {
            try? FileManager.default.removeItem(at: WidgetPhotoLibrary.url(for: photo, in: directory))
        }
        selection = updated
        ids = Set(updated.photos.map(\.messageID))
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetPhotoLibrary.kind)
    }

    private enum FavoriteError: LocalizedError {
        case unavailable

        var errorDescription: String? { "Widget photo storage is unavailable." }
    }
}
