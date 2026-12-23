import Foundation
import Observation
import Photos

@Observable
final class AnalogModel {
    var rolls: [FilmRoll] = []
    var errorMessage: String?
    private(set) var isScanning = false
    /// The roll being imported, and how many scans are done.
    private(set) var importing: (roll: FilmRoll.ID, done: Int)?
    private(set) var failures: [FilmRoll.ID: [ImportFailure]] = [:]

    private var access: FolderAccess?

    func open(_ url: URL) {
        access = FolderAccess(url)
        rolls = []
        failures = [:]
        isScanning = true
        Task {
            defer { isScanning = false }
            do {
                rolls = try await RollScanner.scan(url)
                if rolls.isEmpty { errorMessage = "Fant ingen JPEG-, TIFF- eller PNG-bilder i mappen." }
            } catch {
                errorMessage = "Kunne ikke lese mappen: \(error.localizedDescription)"
            }
        }
    }

    func importRoll(_ id: FilmRoll.ID, album: String) {
        guard importing == nil, let roll = rolls.first(where: { $0.id == id }) else { return }
        importing = (id, 0)
        failures[id] = nil

        Task {
            defer { importing = nil }
            let awake = ScreenAwake()
            defer { awake.end() }
            do {
                let albumName = album.trimmingCharacters(in: .whitespaces)
                var albumID: String?
                if albumName.isEmpty {
                    try await PhotosLibrary.requestAccess(.addOnly)
                } else {
                    try await PhotosLibrary.requestAccess(.readWrite)
                    albumID = try await PhotosLibrary.albumID(named: albumName)
                }

                let importer = RollImporter { [albumID] file, date in
                    try await PhotosLibrary.add(temporaryFile: file, type: .photo, creationDate: date, albumID: albumID)
                }
                let (steps, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
                let updates = Task {
                    for await done in steps { importing = (id, done) }
                }
                let result = await importer.run(roll) { continuation.yield($0) }
                continuation.finish()
                await updates.value

                if let index = rolls.firstIndex(where: { $0.id == id }) {
                    rolls[index].imported.formUnion(result.imported)
                }
                if !result.failures.isEmpty { failures[id] = result.failures }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
