import Photos

@MainActor
final class MessagePhotoAlbum {
    static let preferenceKey = "automaticallySaveMessageMedia"
    static let resaveKey = "resaveAllMessagePhotos"
    private static let savedKey = "savedMessageAttachmentIDs"
    private nonisolated static let title = "sombrero"
    private let defaults = UserDefaults.standard
    private var saved: Set<String>

    init() {
        saved = Set(UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? [])
    }

    var isEnabled: Bool { defaults.object(forKey: Self.preferenceKey) as? Bool ?? true }

    var resaveRequested: Bool { defaults.bool(forKey: Self.resaveKey) }

    func finishResave() { defaults.removeObject(forKey: Self.resaveKey) }

    func needsSave(_ id: String) -> Bool { !saved.contains(id) }

    struct ExistingPhoto {
        let asset: PHAsset
        let inAlbum: Bool
    }

    nonisolated func existingPhotos(named filenames: Set<String>) -> [String: ExistingPhoto] {
        var remaining = filenames
        var matches: [String: ExistingPhoto] = [:]
        func scan(_ photos: PHFetchResult<PHAsset>, inAlbum: Bool) {
            photos.enumerateObjects { asset, _, stop in
                for resource in PHAssetResource.assetResources(for: asset) {
                    let name = resource.originalFilename
                    if remaining.remove(name) != nil {
                        matches[name] = ExistingPhoto(asset: asset, inAlbum: inAlbum)
                    }
                }
                if remaining.isEmpty { stop.pointee = true }
            }
        }
        if let album = album() {
            scan(PHAsset.fetchAssets(in: album, options: nil), inAlbum: true)
        }
        if !remaining.isEmpty {
            scan(PHAsset.fetchAssets(with: .image, options: nil), inAlbum: false)
        }
        return matches
    }

    func restore(_ existing: ExistingPhoto, id: String) async throws {
        if !existing.inAlbum {
            try await changeAlbum { $0.addAssets([existing.asset] as NSArray) }
        }
        remember(id)
    }

    func authorize() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            return await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized
        }
        return status == .authorized
    }

    func save(_ url: URL, id: String, isVideo: Bool, creationDate: Date, resave: Bool = false) async throws {
        guard resave || (isEnabled && needsSave(id)) else { return }
        try await changeAlbum { collection in
            let asset = PHAssetCreationRequest.forAsset()
            asset.creationDate = creationDate
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = url.lastPathComponent
            asset.addResource(with: isVideo ? .video : .photo, fileURL: url, options: options)
            if let placeholder = asset.placeholderForCreatedAsset {
                collection.addAssets([placeholder] as NSArray)
            }
        }
        remember(id)
    }

    private nonisolated func album() -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title == %@", Self.title)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
    }

    private func changeAlbum(_ changes: @escaping (PHAssetCollectionChangeRequest) -> Void) async throws {
        let album = album()
        if let album, !album.canPerform(.addContent) { throw CocoaError(.fileWriteNoPermission) }
        try await PHPhotoLibrary.shared().performChanges {
            let collection: PHAssetCollectionChangeRequest
            if let album {
                guard let request = PHAssetCollectionChangeRequest(for: album) else { return }
                collection = request
            } else {
                collection = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: Self.title)
            }
            changes(collection)
        }
    }

    private func remember(_ id: String) {
        // Automatic export never recreates a copy the user deleted.
        saved.insert(id)
        defaults.set(saved.sorted(), forKey: Self.savedKey)
    }
}
