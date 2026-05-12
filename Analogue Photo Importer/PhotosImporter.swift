//
//  PhotosImporter.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 12/05/2026.
//

import Foundation

/// Imports photos into Apple Photos via AppleScript (Apple Events).
///
/// Marked `nonisolated` because this service does blocking I/O
/// (file system + AppleScript execution) that must NOT run on the
/// main actor. With Swift 6.2's default MainActor isolation, every
/// type is implicitly @MainActor unless opted out — `nonisolated`
/// is that opt-out.
nonisolated enum PhotosImporter {

    // MARK: - Result type

    /// Sendable so it can safely cross from a detached task back
    /// to the MainActor when we update the UI with the result.
    struct ImportResult: Sendable {
        let importedCount: Int
        let albumName: String
        let keywords: [String]
    }

    // MARK: - Errors

    enum ImportError: LocalizedError {
        case noFilesFound
        case scriptError(String)

        nonisolated var errorDescription: String? {
            switch self {
            case .noFilesFound:
                "No files found in the output folder to import."
            case .scriptError(let message):
                "AppleScript error: \(message)"
            }
        }
    }

    // MARK: - Public API

    /// Imports all image files from a folder into Apple Photos.
    ///
    /// This does three things in one AppleScript call:
    /// 1. Finds or creates the target album.
    /// 2. Imports every image file from the folder.
    /// 3. Applies keyword tags to each imported photo.
    ///
    /// - Parameters:
    ///   - folder: The folder containing photos to import (typically the "(edited)" output).
    ///   - albumName: The album to add photos to (created if missing).
    ///   - keywords: Keywords to apply to each imported photo.
    /// - Returns: An `ImportResult` with counts and metadata.
    static func importFolder(
        _ folder: URL,
        albumName: String,
        keywords: [String]
    ) throws -> ImportResult {
        let fileManager = FileManager.default
        let contents = try fileManager.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )

        let imageExtensions: Set<String> = ["jpg", "jpeg", "tiff", "tif", "png", "heic"]
        let imageFiles = contents
            .filter { imageExtensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        guard !imageFiles.isEmpty else {
            throw ImportError.noFilesFound
        }

        let script = buildScript(
            filePaths: imageFiles.map(\.path),
            albumName: albumName,
            keywords: keywords
        )

        print("📸 Importing \(imageFiles.count) photos to album \"\(albumName)\"...")
        try runAppleScript(script)

        return ImportResult(
            importedCount: imageFiles.count,
            albumName: albumName,
            keywords: keywords
        )
    }

    // MARK: - Script building

    /// Builds the AppleScript that Photos will execute.
    ///
    /// The script follows this pattern:
    /// 1. Build a list of POSIX file references for each image.
    /// 2. Tell Photos to import the file list into the target album.
    /// 3. After import, apply keywords to each new media item.
    ///
    /// Key subtlety: `POSIX file` conversions MUST happen outside
    /// the `tell application "Photos"` block. Inside the tell block,
    /// AppleScript scopes the command to Photos, which doesn't know
    /// how to resolve POSIX paths — you get the misleading error
    /// "Application isn't running" (-600).
    ///
    /// Photos' `import` command takes a list of individual file
    /// references, not a folder path.
    private static func buildScript(
        filePaths: [String],
        albumName: String,
        keywords: [String]
    ) -> String {
        let safeAlbum = albumName.replacingOccurrences(of: "\"", with: "\\\"")

        // Build the file list outside the tell block.
        // Each line appends one POSIX file reference to the list.
        var fileListLines = "set fileList to {}\n"
        for path in filePaths {
            let safePath = path.replacingOccurrences(of: "\"", with: "\\\"")
            fileListLines += "set end of fileList to POSIX file \"\(safePath)\"\n"
        }

        let keywordItems = keywords
            .map { "\"\($0.replacingOccurrences(of: "\"", with: "\\\""))\"" }
            .joined(separator: ", ")

        return """
        \(fileListLines)
        tell application "Photos"
            activate

            if not (exists album "\(safeAlbum)") then
                make new album named "\(safeAlbum)"
            end if
            set targetAlbum to album "\(safeAlbum)"

            set importedItems to import fileList into targetAlbum

            set keywordList to {\(keywordItems)}
            repeat with mediaItem in importedItems
                set keywords of mediaItem to keywordList
            end repeat
        end tell
        """
    }

    // MARK: - Script execution

    /// Executes an AppleScript string and throws on error.
    ///
    /// `NSAppleScript` uses Apple Events, which require the main
    /// thread's run loop for inter-process communication. If called
    /// from a background thread, Apple Events silently fail with
    /// misleading errors like "Application isn't running" (-600).
    /// We use `DispatchQueue.main.sync` to bounce onto the main
    /// thread, then throw any error back to the caller.
    private static func runAppleScript(_ source: String) throws {
        var scriptError: ImportError?

        DispatchQueue.main.sync {
            var errorDict: NSDictionary?
            let script = NSAppleScript(source: source)

            script?.executeAndReturnError(&errorDict)

            if let errorDict {
                print("❌ AppleScript error dict: \(errorDict)")
                let message = errorDict[NSAppleScript.errorMessage] as? String
                    ?? "Unknown AppleScript error"
                let errorNumber = errorDict[NSAppleScript.errorNumber] as? Int
                let fullMessage = errorNumber != nil
                    ? "\(message) (error \(errorNumber!))"
                    : message
                scriptError = .scriptError(fullMessage)
            }
        }

        if let scriptError {
            throw scriptError
        }
    }
}
