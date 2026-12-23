import Foundation
import Photos
import Testing
@testable import Bildesluse

/// Uses the real Photos library, so it only runs when asked to. The build
/// server does this in a simulator that has been given access.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["BILDESLUSE_PHOTOS"] == "1"), .serialized)
struct PhotosTests {
    @Test func importsPhotosAndVideoWithoutRaw() async throws {
        print("Tilgang:", PHPhotoLibrary.authorizationStatus(for: .readWrite).rawValue, PHPhotoLibrary.authorizationStatus(for: .addOnly).rawValue)
        try await PhotosLibrary.requestAccess(.readWrite)
        let card = try TemporaryFolder(), storage = try TemporaryFolder(), other = try TemporaryFolder()
        try makeCard(in: card)
        let start = Date()
        let items = try await CardScanner.scan(card.url).items
        let engine = ImportEngine(cardFolder: card.url, storageFolder: storage.url, log: ImportLog(file: other.url.appendingPathComponent("logg.txt")))
        let report = await engine.run(items.map { ImportJob(item: $0, destination: $0.kind.defaultDestination) }) { _ in }
        #expect(report.failures.map(\.reason) == [])
        #expect(report.toPhotos == 3)

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var resources: [[PHAssetResource]] = []
        PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in
            let list = PHAssetResource.assetResources(for: asset)
            if list.contains(where: { $0.originalFilename.hasPrefix("DSCF") }) { resources.append(list) }
        }
        #expect(start <= Date())
        #expect(resources.count >= 3)
        // One resource each: no RAW has come along.
        #expect(resources.allSatisfy { $0.count == 1 })
    }

    @Test func putsScansInAlbumWithTheRollDate() async throws {
        try await PhotosLibrary.requestAccess(.readWrite)
        let folder = try TemporaryFolder()
        _ = try folder.file("001.jpg", jpegData())
        var roll = try #require(try await RollScanner.scan(folder.url).first)
        roll.name = "Test"
        roll.date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 8, day: 2)))

        let albumName = "Test \(UUID().uuidString)"
        let albumID = try await PhotosLibrary.albumID(named: albumName)
        #expect(try await PhotosLibrary.albumID(named: albumName) == albumID)
        let result = await RollImporter { file, date in
            try await PhotosLibrary.add(temporaryFile: file, type: .photo, creationDate: date, albumID: albumID)
        }.run(roll) { _ in }
        #expect(result.failures.map(\.reason) == [])

        let album = try #require(PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject)
        let assets = PHAsset.fetchAssets(in: album, options: nil)
        #expect(assets.count == 1)
        #expect(assets.firstObject?.creationDate.map(ScanWriter.exifString) == "2026:08:02 12:00:00")
    }
}
