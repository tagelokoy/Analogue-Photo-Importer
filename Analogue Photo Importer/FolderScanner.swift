//
//  FolderScanner.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 07/05/2026.
//

import Foundation
import UniformTypeIdentifiers

/// Recursively walks a folder tree and detects rolls of scanned photos.
///
/// The rule is simple: if a folder contains image files, it's a roll.
/// If it doesn't, recurse into its subfolders. This handles any depth
/// — select a top-level "Scans" folder and every roll inside is found,
/// whether it's one level down or five.
enum FolderScanner {

    private static let supportedImageTypes: Set<UTType> = [
        .jpeg,
        .tiff,
        .png,
        .heic,
    ]

    /// Recursively scans the given folder and returns all detected rolls.
    ///
    /// A folder that directly contains image files is treated as a roll.
    /// A folder that contains only subfolders (no images) is treated as
    /// a grouping directory — we recurse into each subfolder looking for
    /// rolls deeper down.
    static func scan(folder: URL) throws -> [Roll] {
        let contents = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentTypeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        var subfolders: [URL] = []
        var images: [URL] = []

        for item in contents {
            let values = try item.resourceValues(forKeys: [.isDirectoryKey, .contentTypeKey])
            if values.isDirectory == true {
                subfolders.append(item)
            } else if let type = values.contentType, isImageType(type) {
                images.append(item)
            }
        }

        // If this folder has images, it IS a roll — don't recurse deeper.
        if !images.isEmpty {
            return [Roll(
                folderURL: folder,
                folderName: folder.lastPathComponent,
                photos: images.sorted { $0.lastPathComponent < $1.lastPathComponent }
            )]
        }

        // No images here — recurse into subfolders.
        // flatMap collects all rolls from all branches into one flat array.
        return try subfolders
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .flatMap { try scan(folder: $0) }
    }

    private static func isImageType(_ type: UTType) -> Bool {
        supportedImageTypes.contains(where: { type.conforms(to: $0) })
    }
}
