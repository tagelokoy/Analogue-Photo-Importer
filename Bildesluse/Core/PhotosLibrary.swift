import Foundation
import Photos

/// Adds files to Apple Photos.
nonisolated enum PhotosLibrary {
    enum LibraryError: LocalizedError {
        case accessDenied
        case albumMissing

        var errorDescription: String? {
            switch self {
            case .accessDenied:
                "Appen har ikke tilgang til Bilder. Slå på tilgang i Innstillinger → Personvern og sikkerhet → Bilder."
            case .albumMissing:
                "Albumet ble ikke funnet i Bilder."
            }
        }
    }

    /// Adding files needs `.addOnly`. Working with albums needs `.readWrite`.
    static func requestAccess(_ level: PHAccessLevel) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: level)
        guard status == .authorized || (level == .readWrite && status == .limited) else {
            throw LibraryError.accessDenied
        }
    }

    /// Hands a file over to Photos. The file is moved, so pass a temporary
    /// copy and never the original.
    static func add(
        temporaryFile: URL,
        type: PHAssetResourceType,
        creationDate: Date? = nil,
        albumID: String? = nil
    ) async throws {
        let name = temporaryFile.lastPathComponent
        try await PHPhotoLibrary.shared().performChanges {
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = true
            options.originalFilename = name

            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: type, fileURL: temporaryFile, options: options)
            if let creationDate { request.creationDate = creationDate }

            if let albumID,
               let album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject,
               let asset = request.placeholderForCreatedAsset {
                PHAssetCollectionChangeRequest(for: album)?.addAssets([asset] as NSArray)
            }
        }
    }

    /// Returns the ID of the album with this name, and creates it if needed.
    static func albumID(named name: String) async throws -> String {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", name)
        let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options)
        if let album = existing.firstObject { return album.localIdentifier }

        try await PHPhotoLibrary.shared().performChanges {
            _ = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
        }
        let created = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options)
        guard let album = created.firstObject else { throw LibraryError.albumMissing }
        return album.localIdentifier
    }
}
