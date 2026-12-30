import Foundation

/// Keeps a folder the user has picked open for reading and writing.
///
/// Apps only reach folders outside their own area after the user picks them,
/// and only between `start` and `stop` calls. This object pairs the two.
final class FolderAccess {
    let url: URL
    private let isScoped: Bool

    init(_ url: URL) {
        self.url = url
        isScoped = url.startAccessingSecurityScopedResource()
    }

    isolated deinit {
        if isScoped { url.stopAccessingSecurityScopedResource() }
    }

    /// The name shown in Files or Finder.
    var displayName: String {
        (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? url.lastPathComponent
    }
}
