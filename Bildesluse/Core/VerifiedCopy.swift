import CryptoKit
import Foundation

/// Copies files and proves that the copy is identical to the original.
///
/// The source is only ever read. The copy is written under a temporary name
/// and gets its real name after it has been read back and compared, so a file
/// with a proper name is always complete, even if the cable is pulled.
nonisolated enum VerifiedCopy {
    enum Outcome: Equatable, Sendable {
        case copied(URL)
        case alreadyThere(URL)
    }

    enum CopyError: LocalizedError {
        case mismatch

        var errorDescription: String? {
            "Kopien er ikke lik originalen."
        }
    }

    private static let chunkSize = 4 * 1024 * 1024

    static func copy(
        _ source: URL,
        intoFolder folder: URL,
        progress: (Int64) -> Void = { _ in }
    ) throws -> Outcome {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let partial = folder.appendingPathComponent(".\(UUID().uuidString).delvis")
        // Only ever removes our own unfinished file.
        defer { try? fileManager.removeItem(at: partial) }

        let sourceHash = try copyBytes(from: source, to: partial, progress: progress)
        guard try hash(of: partial) == sourceHash else { throw CopyError.mismatch }

        if let date = try? source.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
            try? fileManager.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: partial.path)
        }

        // Never overwrite: an identical file is reused, a different one gets
        // to keep its name and the new file is numbered.
        var number = 1
        while true {
            let target = folder.appendingPathComponent(numbered(source, number))
            if !fileManager.fileExists(atPath: target.path) {
                try fileManager.moveItem(at: partial, to: target)
                return .copied(target)
            }
            if fileSize(target) == fileSize(partial), try hash(of: target) == sourceHash {
                return .alreadyThere(target)
            }
            number += 1
        }
    }

    private static func numbered(_ source: URL, _ number: Int) -> String {
        guard number > 1 else { return source.lastPathComponent }
        let base = source.deletingPathExtension().lastPathComponent
        return "\(base)-\(number).\(source.pathExtension)"
    }

    private static func fileSize(_ url: URL) -> Int64? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value
    }

    private static func copyBytes(from source: URL, to target: URL, progress: (Int64) -> Void) throws -> SHA256.Digest {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        try Data().write(to: target)
        let output = try FileHandle(forWritingTo: target)
        defer { try? output.close() }

        var hasher = SHA256()
        while try autoreleasepool(invoking: {
            try Task.checkCancellation()
            guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            try output.write(contentsOf: chunk)
            progress(Int64(chunk.count))
            return true
        }) {}
        try output.synchronize()
        return hasher.finalize()
    }

    private static func hash(of url: URL) throws -> SHA256.Digest {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        // Bypass the cache so the check reads what is on the disk.
        _ = fcntl(input.fileDescriptor, F_NOCACHE, 1)

        var hasher = SHA256()
        while try autoreleasepool(invoking: {
            try Task.checkCancellation()
            guard let chunk = try input.read(upToCount: chunkSize), !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize()
    }
}
