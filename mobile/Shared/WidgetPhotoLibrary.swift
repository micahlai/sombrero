import Foundation

enum WidgetPhotoLibrary {
    static let group = "group.com.micahlai.sombrero.mobile"
    static let kind = "SombreroPhotos"

    struct Photo: Codable {
        let messageID: String
        let fileID: UUID
    }

    struct Selection: Codable {
        var profile: String?
        var changedAt: Date = .now
        var photos: [Photo] = []
    }

    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("WidgetPhotos", isDirectory: true)
    }

    static func load(from directory: URL) throws -> Selection {
        let url = directory.appendingPathComponent("selection.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return Selection() }
        return try JSONDecoder().decode(Selection.self, from: Data(contentsOf: url))
    }

    static func save(_ selection: Selection, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(selection).write(to: directory.appendingPathComponent("selection.json"),
                                                  options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func url(for photo: Photo, in directory: URL) -> URL {
        directory.appendingPathComponent(photo.fileID.uuidString).appendingPathExtension("jpg")
    }
}
