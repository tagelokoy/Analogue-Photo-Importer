import Foundation

/// Moves files from an inbox, usually in iCloud Drive, to the storage disk.
///
/// This is the only part of the app that deletes the user's files, so it is
/// strict: it looks only in the subfolders the app itself creates, takes only
/// RAF and video files, and removes a file only after the copy on the disk
/// has been read back and found identical.
nonisolated enum InboxMover {
    struct Report: Sendable {
        var moved = 0
        var failures: [ImportFailure] = []
    }

    enum MoveError: LocalizedError {
        case inboxMissing
        case storageMissing
        case overlapping

        var errorDescription: String? {
            switch self {
            case .inboxMissing: "Fant ikke innboksen."
            case .storageMissing: "Disken er ikke tilkoblet."
            case .overlapping: "Innboksen og lagringsmappen kan ikke være samme mappe eller ligge i hverandre."
            }
        }
    }

    private static let subfolders = [MediaKind.raw, .logVideo].map(\.storageSubfolder)
    private static let extensions: Set<String> = ["raf", "mov", "mp4"]

    /// Files still in iCloud are downloaded one at a time when they are read,
    /// so the Mac never needs room for the whole inbox.
    @concurrent
    static func run(
        inbox: URL,
        storage: URL,
        moving: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> Report {
        guard isReachable(inbox) else { throw MoveError.inboxMissing }
        guard isReachable(storage) else { throw MoveError.storageMissing }
        guard !overlaps(inbox, storage) else { throw MoveError.overlapping }

        var report = Report()
        for path in waitingFiles(in: inbox) {
            try Task.checkCancellation()
            // The disk may be unplugged at any time. Without this check, new
            // folders could be created where it used to be.
            guard isReachable(storage) else { throw MoveError.storageMissing }

            let source = inbox.appendingPathComponent(path)
            moving(source.lastPathComponent)
            do {
                let folder = storage.appendingPathComponent((path as NSString).deletingLastPathComponent)
                _ = try VerifiedCopy.copy(source, intoFolder: folder)
                try remove(source)
                report.moved += 1
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                report.failures.append(ImportFailure(name: source.lastPathComponent, reason: error.localizedDescription))
            }
        }
        removeOldEmptyFolders(in: inbox)
        return report
    }

    /// Paths relative to the inbox, such as `RAF/2026-12-30/DSCF0001.RAF`.
    static func waitingFiles(in inbox: URL) -> [String] {
        subfolders.flatMap { subfolder -> [String] in
            let root = inbox.appendingPathComponent(subfolder)
            guard let enumerator = FileManager.default.enumerator(atPath: root.path) else { return [] }
            var found: [String] = []
            while let path = enumerator.nextObject() as? String {
                let isHidden = path.split(separator: "/").contains { $0.hasPrefix(".") }
                guard !isHidden,
                      extensions.contains((path as NSString).pathExtension.lowercased()),
                      enumerator.fileAttributes?[.type] as? FileAttributeType == .typeRegular else { continue }
                found.append(subfolder + "/" + path)
            }
            return found.sorted()
        }
    }

    private static func isReachable(_ url: URL) -> Bool {
        (try? url.checkResourceIsReachable()) == true
    }

    private static func overlaps(_ first: URL, _ second: URL) -> Bool {
        let first = first.resolvingSymlinksInPath().pathComponents
        let second = second.resolvingSymlinksInPath().pathComponents
        return first.starts(with: second) || second.starts(with: first)
    }

    /// Goes through a file coordinator so iCloud notices the deletion.
    private static func remove(_ url: URL) throws {
        var coordinationError: NSError?
        var removalError: (any Error)?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { url in
            do { try FileManager.default.removeItem(at: url) } catch { removalError = error }
        }
        if let coordinationError { throw coordinationError }
        if let removalError { throw removalError }
    }

    /// Removes day folders that have been empty for a day. Newer ones are
    /// left alone, since the iPad may still be putting files there.
    private static func removeOldEmptyFolders(in inbox: URL) {
        for subfolder in subfolders {
            let root = inbox.appendingPathComponent(subfolder)
            for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
                let day = root.appendingPathComponent(name)
                guard let contents = try? FileManager.default.contentsOfDirectory(atPath: day.path),
                      contents.allSatisfy({ $0 == ".DS_Store" }),
                      let changed = try? day.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      changed < Date(timeIntervalSinceNow: -86_400) else { continue }
                try? FileManager.default.removeItem(at: day.appendingPathComponent(".DS_Store"))
                // rmdir only ever removes an empty folder.
                rmdir(day.path)
            }
        }
    }
}
