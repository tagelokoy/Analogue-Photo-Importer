import Foundation
import Observation

/// A folder the user has picked, remembered between launches.
@Observable
final class SavedFolder {
    /// The folder for RAW and video to grade.
    static let storage = SavedFolder(key: "storageFolder")

    private(set) var access: FolderAccess?
    /// Name of a remembered folder, also while its disk is unplugged.
    private(set) var name: String?

    private let bookmarkKey: String
    private let nameKey: String

    #if os(macOS)
    private static let creationOptions: URL.BookmarkCreationOptions = .withSecurityScope
    private static let resolutionOptions: URL.BookmarkResolutionOptions = .withSecurityScope
    #else
    private static let creationOptions: URL.BookmarkCreationOptions = []
    private static let resolutionOptions: URL.BookmarkResolutionOptions = []
    #endif

    init(key: String) {
        bookmarkKey = key + "Bookmark"
        nameKey = key + "Name"
        name = UserDefaults.standard.string(forKey: nameKey)
        reconnect()
    }

    var isAvailable: Bool {
        guard let access else { return false }
        return (try? access.url.checkResourceIsReachable()) == true
    }

    var isInICloud: Bool {
        guard let access else { return false }
        return FileManager.default.isUbiquitousItem(at: access.url)
    }

    var freeSpace: Int64? {
        guard let access,
              let values = try? access.url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
              let capacity = values.volumeAvailableCapacity, capacity > 0 else { return nil }
        return Int64(capacity)
    }

    func choose(_ url: URL) {
        let access = FolderAccess(url)
        self.access = access
        name = access.displayName
        UserDefaults.standard.set(name, forKey: nameKey)
        // Without a bookmark the folder still works, but must be picked again next time.
        let bookmark = try? url.bookmarkData(options: Self.creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
    }

    /// Tries to find the remembered folder again, for example after its disk
    /// has been plugged back in.
    func reconnect() {
        guard !isAvailable, let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: Self.resolutionOptions,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            access = nil
            return
        }
        adopt(url, isStale: isStale)
    }

    /// Same as `reconnect`, but looks for the folder off the main thread. Made
    /// for asking again and again whether a disk has appeared.
    func reconnectInBackground() async {
        guard !isAvailable, let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        guard let found = await Self.resolve(bookmark, options: Self.resolutionOptions) else {
            access = nil
            return
        }
        adopt(found.url, isStale: found.isStale)
    }

    @concurrent
    private static func resolve(_ bookmark: Data, options: URL.BookmarkResolutionOptions) async -> (url: URL, isStale: Bool)? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: options,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        return (url, isStale)
    }

    private func adopt(_ url: URL, isStale: Bool) {
        let candidate = FolderAccess(url)
        guard (try? url.checkResourceIsReachable()) == true else {
            access = nil
            return
        }
        access = candidate
        if isStale { choose(url) }
    }
}
