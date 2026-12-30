import Foundation
import Observation
import Photos

@Observable
final class FujifilmModel {
    enum Phase {
        case start
        case scanning(found: Int)
        case review
        case importing(ImportProgress)
        case finished(ImportReport)
    }

    private(set) var phase: Phase = .start
    private(set) var scan = ScanResult()
    private(set) var cardName = ""
    private(set) var importedKeys: Set<String> = []
    var errorMessage: String?

    let storage = SavedFolder.storage
    var disabledKinds: Set<MediaKind> = []
    var skipsImported = true
    var unknownVideoDestination: Destination = .storage

    private var card: FolderAccess?
    private var work: Task<Void, Never>?

    // MARK: - Review

    func destination(for kind: MediaKind) -> Destination {
        kind == .unknownVideo ? unknownVideoDestination : kind.defaultDestination
    }

    /// All files of a kind that would be imported, before the on/off switch.
    func items(of kind: MediaKind) -> [CardItem] {
        scan.items.filter { $0.kind == kind && !(skipsImported && importedKeys.contains($0.logKey)) }
    }

    var kindsOnCard: [MediaKind] {
        MediaKind.allCases.filter { kind in scan.items.contains { $0.kind == kind } }
    }

    var alreadyImportedCount: Int {
        scan.items.count { importedKeys.contains($0.logKey) }
    }

    /// Files on the card that have no copy yet. Counts the whole card, also
    /// what was switched off or could not be read.
    var notImportedCount: Int {
        scan.items.count - alreadyImportedCount + scan.unreadable.count
    }

    var jobs: [ImportJob] {
        kindsOnCard
            .filter { !disabledKinds.contains($0) }
            .flatMap { kind in items(of: kind).map { ImportJob(item: $0, destination: destination(for: kind)) } }
    }

    /// Why the import cannot start, or nil when it can.
    var blocker: String? {
        let jobs = jobs
        guard !jobs.isEmpty else { return "Ingen filer er valgt." }
        let storageBytes = jobs.filter { $0.destination == .storage }.reduce(0) { $0 + $1.item.size }
        guard storageBytes > 0 else { return nil }
        guard storage.isAvailable else {
            return storage.name == nil
                ? "Velg en lagringsmappe for RAW og video til grading."
                : "Fant ikke lagringsmappen. Koble til disken eller velg mappen på nytt."
        }
        if let free = storage.freeSpace, free < storageBytes {
            return "Det er ikke nok plass i lagringsmappen. Den trenger \(storageBytes.formatted(.byteCount(style: .file))), men har \(free.formatted(.byteCount(style: .file)))."
        }
        return nil
    }

    // MARK: - Actions

    func openCard(_ url: URL) {
        let access = FolderAccess(url)
        card = access
        cardName = access.displayName
        disabledKinds = []
        phase = .scanning(found: 0)

        work = Task {
            do {
                let (counts, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
                async let scanning = CardScanner.scan(url) { continuation.yield($0) }
                let updates = Task {
                    for await count in counts { phase = .scanning(found: count) }
                }
                defer { continuation.finish(); updates.cancel() }

                let result = try await scanning
                continuation.finish()
                await updates.value
                importedKeys = await ImportLog.shared.importedKeys()
                scan = result
                phase = .review
            } catch {
                if !(error is CancellationError) {
                    errorMessage = "Kunne ikke lese kortet: \(error.localizedDescription)"
                }
                reset()
            }
        }
    }

    func startImport(album: String) {
        guard let card, blocker == nil else { return }
        let jobs = jobs
        let storageAccess = jobs.contains { $0.destination == .storage } ? storage.access : nil
        var engine = ImportEngine(cardFolder: card.url, storageFolder: storageAccess?.url)
        phase = .importing(ImportProgress(totalFiles: jobs.count))

        work = Task {
            // Keeps the folder open until the import is done.
            defer { withExtendedLifetime(storageAccess) {} }
            do {
                if jobs.contains(where: { $0.destination == .photos }) {
                    let albumID = try await PhotosLibrary.prepare(album: album)
                    engine.addToPhotos = { file, kind in
                        try await PhotosLibrary.add(temporaryFile: file, type: kind == .photo ? .photo : .video, albumID: albumID)
                    }
                }
            } catch {
                errorMessage = error.localizedDescription
                phase = .review
                return
            }

            let awake = ScreenAwake()
            defer { awake.end() }

            let (steps, continuation) = AsyncStream.makeStream(of: ImportProgress.self, bufferingPolicy: .bufferingNewest(1))
            let updates = Task {
                for await step in steps { phase = .importing(step) }
            }
            let report = await engine.run(jobs) { continuation.yield($0) }
            continuation.finish()
            await updates.value
            importedKeys = await ImportLog.shared.importedKeys()
            phase = .finished(report)
        }
    }

    func cancel() {
        work?.cancel()
    }

    /// Back to the overview, to run what did not get through.
    func reviewAgain() {
        Task {
            importedKeys = await ImportLog.shared.importedKeys()
            skipsImported = true
            phase = .review
        }
    }

    func reset() {
        work = nil
        card = nil
        scan = ScanResult()
        phase = .start
    }
}
