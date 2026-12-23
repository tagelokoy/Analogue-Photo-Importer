import Foundation
import Photos

nonisolated struct ImportJob: Sendable {
    let item: CardItem
    let destination: Destination
}

nonisolated struct ImportProgress: Sendable {
    var finishedFiles = 0
    var totalFiles = 0
    var copiedBytes: Int64 = 0
    var totalBytes: Int64 = 0
    var currentName = ""

    var fraction: Double {
        totalBytes > 0 ? min(1, Double(copiedBytes) / Double(totalBytes)) : 0
    }
}

nonisolated struct ImportFailure: Identifiable, Sendable {
    let id = UUID()
    let name: String
    let reason: String
}

nonisolated struct ImportReport: Sendable {
    var toPhotos = 0
    var toStorage = 0
    var alreadyInStorage = 0
    var failures: [ImportFailure] = []
    var wasCancelled = false
    /// Set when the card or the storage disk disappeared underway.
    var stoppedReason: String?
    var notStarted = 0

    var isComplete: Bool { failures.isEmpty && !wasCancelled && stoppedReason == nil }
}

/// Runs an import, one file at a time. Never changes anything on the card.
nonisolated struct ImportEngine: Sendable {
    typealias PhotosSink = @Sendable (_ temporaryFile: URL, _ kind: MediaKind) async throws -> Void

    let cardFolder: URL
    let storageFolder: URL?
    var log: ImportLog = .shared
    var addToPhotos: PhotosSink = { file, kind in
        try await PhotosLibrary.add(temporaryFile: file, type: kind == .photo ? .photo : .video)
    }

    @concurrent
    func run(_ jobs: [ImportJob], progress report: @escaping @Sendable (ImportProgress) -> Void) async -> ImportReport {
        var result = ImportReport()
        var progress = ImportProgress(
            totalFiles: jobs.count,
            totalBytes: jobs.reduce(0) { $0 + $1.item.size }
        )

        for (index, job) in jobs.enumerated() {
            if Task.isCancelled {
                result.wasCancelled = true
                result.notStarted = jobs.count - index
                break
            }
            if let reason = missingDisk() {
                result.stoppedReason = reason
                result.notStarted = jobs.count - index
                break
            }

            let bytesBefore = progress.copiedBytes
            progress.currentName = job.item.name
            report(progress)

            do {
                switch job.destination {
                case .photos:
                    try await sendToPhotos(job.item) { progress.copiedBytes += $0; report(progress) }
                    result.toPhotos += 1
                case .storage:
                    let outcome = try store(job.item) { progress.copiedBytes += $0; report(progress) }
                    switch outcome {
                    case .copied: result.toStorage += 1
                    case .alreadyThere: result.alreadyInStorage += 1
                    }
                }
                // A log error only means the file may be offered again later.
                try? await log.add(job.item.logKey)
            } catch is CancellationError {
                result.wasCancelled = true
                result.notStarted = jobs.count - index
                break
            } catch {
                result.failures.append(ImportFailure(name: job.item.name, reason: error.localizedDescription))
            }

            progress.copiedBytes = bytesBefore + job.item.size
            progress.finishedFiles = index + 1
            report(progress)
        }
        return result
    }

    private func missingDisk() -> String? {
        if (try? cardFolder.checkResourceIsReachable()) != true {
            return "Kortet ble koblet fra."
        }
        if let storageFolder, (try? storageFolder.checkResourceIsReachable()) != true {
            return "Lagringsmappen ble koblet fra."
        }
        return nil
    }

    private func sendToPhotos(_ item: CardItem, progress: (Int64) -> Void) async throws {
        // Photos cannot be trusted to read straight from an external disk, so
        // it gets a verified copy from the app's own temporary folder.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        guard case .copied(let copy) = try VerifiedCopy.copy(item.url, intoFolder: folder, progress: progress) else { return }
        try await addToPhotos(copy, item.kind)
    }

    private func store(_ item: CardItem, progress: (Int64) -> Void) throws -> VerifiedCopy.Outcome {
        guard let storageFolder else { throw CocoaError(.fileNoSuchFile) }
        let day = item.date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let folder = storageFolder
            .appendingPathComponent(item.kind.storageFolderName)
            .appendingPathComponent(day)
        return try VerifiedCopy.copy(item.url, intoFolder: folder, progress: progress)
    }
}
