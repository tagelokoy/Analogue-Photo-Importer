import Foundation
import UniformTypeIdentifiers

/// One roll of scanned film: a folder with image files.
nonisolated struct FilmRoll: Identifiable, Sendable {
    let folder: URL
    let scans: [URL]

    var name = ""
    var date = Date()
    var filmStock = ""
    var imported: Set<URL> = []

    var id: URL { folder }
    var displayName: String { name.isEmpty ? folder.lastPathComponent : name }
    var remaining: [URL] { scans.filter { !imported.contains($0) } }
}

nonisolated enum RollScanner {
    private static let types: [UTType] = [.jpeg, .tiff, .png]

    /// A folder with images is a roll. A folder without is searched for rolls.
    @concurrent
    static func scan(_ folder: URL) async throws -> [FilmRoll] {
        try rolls(in: folder)
    }

    private static func rolls(in folder: URL) throws -> [FilmRoll] {
        let contents = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        let scans = contents.filter { url in
            guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
            return types.contains { type.conforms(to: $0) }
        }
        if !scans.isEmpty { return [FilmRoll(folder: folder, scans: scans)] }

        return try contents
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .flatMap { try rolls(in: $0) }
    }
}
