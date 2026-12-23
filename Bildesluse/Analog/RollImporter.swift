import Foundation

nonisolated struct RollImporter: Sendable {
    typealias PhotosSink = @Sendable (_ temporaryFile: URL, _ date: Date) async throws -> Void

    struct Result: Sendable {
        var imported: Set<URL> = []
        var failures: [ImportFailure] = []
    }

    let addToPhotos: PhotosSink

    /// The scans get the roll's date from 12:00:00, one second apart, so
    /// Photos shows them in the order they were taken.
    @concurrent
    func run(_ roll: FilmRoll, progress: @escaping @Sendable (Int) -> Void) async -> Result {
        var result = Result()
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: roll.date) ?? roll.date
        let caption = [roll.name, roll.filmStock].filter { !$0.isEmpty }.joined(separator: " – ")
        let keywords = ["analog", roll.filmStock].filter { !$0.isEmpty }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }

        for (index, scan) in roll.scans.enumerated() where !roll.imported.contains(scan) {
            if Task.isCancelled { break }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let copy = folder.appendingPathComponent(scan.lastPathComponent)
                let date = noon.addingTimeInterval(Double(index))
                try ScanWriter.write(scan, to: copy, date: date, caption: caption, keywords: keywords)
                try await addToPhotos(copy, date)
                result.imported.insert(scan)
            } catch {
                result.failures.append(ImportFailure(name: scan.lastPathComponent, reason: error.localizedDescription))
            }
            progress(result.imported.count + result.failures.count)
        }
        return result
    }
}
