import Foundation

/// Remembers which files have been imported, so a card that is not emptied
/// between imports does not create duplicates. One line per file.
actor ImportLog {
    static let shared = ImportLog(
        file: URL.applicationSupportDirectory.appendingPathComponent("importert.txt")
    )

    private let file: URL
    private var keys: Set<String>?

    init(file: URL) {
        self.file = file
    }

    func importedKeys() -> Set<String> {
        if let keys { return keys }
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let loaded = Set(text.split(separator: "\n").map(String.init))
        keys = loaded
        return loaded
    }

    func add(_ key: String) throws {
        guard !importedKeys().contains(key) else { return }
        let line = Data((key + "\n").utf8)
        if FileManager.default.fileExists(atPath: file.path) {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } else {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try line.write(to: file)
        }
        keys?.insert(key)
    }
}
