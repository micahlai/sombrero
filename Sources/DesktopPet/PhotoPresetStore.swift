import Foundation

final class PhotoPresetStore {
    struct Tile {
        let name: String
        let thumbnail: Data?
    }

    private struct Entry: Codable {
        var grade: Data?
        var thumbnail: Data?

        init(grade: Data, thumbnail: Data?) {
            self.grade = grade
            self.thumbnail = thumbnail
        }

        init(from decoder: Decoder) throws {
            if let values = try? decoder.container(keyedBy: CodingKeys.self) {
                grade = try? values.decode(Data.self, forKey: .grade)
                thumbnail = try? values.decode(Data.self, forKey: .thumbnail)
            } else {
                // Version 1 stored only the encoded grade as a base64 string.
                grade = try? decoder.singleValueContainer().decode(Data.self)
            }
        }
    }

    private struct File: Codable {
        var version = 2
        var grades: [String: Entry] = [:]
    }

    enum Failure: LocalizedError {
        case blank, duplicate, unreadable
        var errorDescription: String? {
            switch self {
            case .blank: return "Enter a preset name."
            case .duplicate: return "That name is already in use."
            case .unreadable: return "This preset could not be read."
            }
        }
    }

    private let url: URL

    init(directory: URL? = nil) {
        url = (directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WatercolorDuck", isDirectory: true)).appendingPathComponent("PhotoPresets.json")
    }

    func tiles() throws -> [Tile] {
        let grades = try read().grades
        return grades.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { Tile(name: $0, thumbnail: grades[$0]?.thumbnail) }
    }

    func load(_ name: String) throws -> PhotoGrade {
        guard let data = try read().grades[name]?.grade, let grade = try? JSONDecoder().decode(PhotoGrade.self, from: data),
              grade.isValid else { throw Failure.unreadable }
        return grade
    }

    func save(_ grade: PhotoGrade, name: String, thumbnail: Data? = nil, replacing: Bool = false) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Failure.blank }
        var file = try read()
        guard replacing || file.grades[name] == nil else { throw Failure.duplicate }
        guard grade.isValid else { throw Failure.unreadable }
        file.version = 2
        file.grades[name] = try Entry(grade: JSONEncoder().encode(grade), thumbnail: thumbnail)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(file).write(to: url, options: .atomic)
    }

    private func read() throws -> File {
        guard FileManager.default.fileExists(atPath: url.path) else { return File() }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        guard (1...2).contains(file.version) else { throw Failure.unreadable }
        return file
    }
}
