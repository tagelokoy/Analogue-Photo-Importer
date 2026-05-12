//
//  Roll.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 07/05/2026.
//

import Foundation

/// A single roll of scanned film — a folder containing image files.
struct Roll: Identifiable {
    let id = UUID()

    /// The folder on disk that contains this roll's scans.
    let folderURL: URL

    /// The original folder name from disk, used as fallback display name.
    let folderName: String

    /// URLs of the image files in this roll, sorted alphabetically.
    let photos: [URL]

    // MARK: - User-editable metadata
    // These are `var` (not `let`) so RollDetailView can write to them
    // through a Binding. The defaults here are overridden at scan time
    // with sticky values from the user's last session.

    /// The Seinfeld-style roll name. Required before import.
    var name: String = ""

    /// When the photos were taken (not scanned).
    var shootDate = Date()

    /// The film stock used for this roll (e.g. "Kodak Portra 400").
    var filmStock: String = ""

    // MARK: - Processing state

    /// The result of the last EXIF rewrite, if any.
    var exifResult: EXIFRewriter.RewriteResult?

    /// The result of the last Photos import, if any.
    var importResult: PhotosImporter.ImportResult?

    // MARK: - Computed properties

    var photoCount: Int { photos.count }
    var displayName: String { name.isEmpty ? folderName : name }

    /// Whether this roll is ready for EXIF rewrite (name is required).
    var isReadyForRewrite: Bool { !name.isEmpty }
}
