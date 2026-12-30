import Foundation

nonisolated struct CardItem: Identifiable, Hashable, Sendable {
    let url: URL
    let kind: MediaKind
    let size: Int64
    let date: Date

    var id: URL { url }
    var name: String { url.lastPathComponent }

    /// Identifies this exact file in the import log. The date matters:
    /// uncompressed RAF files all have the same size, and the camera reuses
    /// file names after DSCF9999.
    var logKey: String { "\(name)|\(size)|\(Int(date.timeIntervalSince1970))" }
}

nonisolated struct ScanResult: Sendable {
    var items: [CardItem] = []
    /// Files that are not photos or video, such as the camera's own index files.
    var ignoredCount = 0
    /// Files or folders that could not be read.
    var unreadable: [String] = []
}

nonisolated enum CardScanner {
    @concurrent
    static func scan(_ root: URL, found: @escaping @Sendable (Int) -> Void = { _ in }) async throws -> ScanResult {
        try scanNow(root, found: found)
    }

    private static func scanNow(_ root: URL, found: @Sendable (Int) -> Void) throws -> ScanResult {
        var result = ScanResult()
        var unreadable: [String] = []
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, _ in
                unreadable.append(url.lastPathComponent)
                return true
            }
        ) else {
            throw CocoaError(.fileReadNoPermission)
        }

        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            guard let values = try? url.resourceValues(forKeys: keys) else {
                unreadable.append(url.lastPathComponent)
                continue
            }
            guard values.isRegularFile == true else { continue }
            guard let kind = MediaKind.classify(url) else {
                result.ignoredCount += 1
                continue
            }
            result.items.append(CardItem(
                url: url,
                kind: kind,
                size: Int64(values.fileSize ?? 0),
                date: values.contentModificationDate ?? .distantPast
            ))
            if result.items.count.isMultiple(of: 25) { found(result.items.count) }
        }

        result.unreadable = unreadable
        result.items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return result
    }
}
