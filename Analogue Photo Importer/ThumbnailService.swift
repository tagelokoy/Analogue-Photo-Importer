//
//  ThumbnailService.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 07/05/2026.
//

import AppKit
import QuickLookThumbnailing

/// Generates thumbnails for image files using the system's QuickLook engine.
///
/// QLThumbnailGenerator is the same engine Finder uses for its icon previews.
/// It caches results system-wide, so reopening the same folder is nearly instant.
enum ThumbnailService {

    /// Generates a thumbnail for the image at the given URL.
    ///
    /// The `size` parameter controls the point size of the generated
    /// thumbnail. At 2× Retina, a 120pt request yields 240px — fine for
    /// the grid — while a 300pt request yields 600px for hover previews.
    static func generateThumbnail(for url: URL, size: CGFloat = 120) async -> NSImage? {
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let pointSize = CGSize(width: size, height: size)

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: pointSize,
            scale: scale,
            representationTypes: .thumbnail
        )

        let generator = QLThumbnailGenerator.shared

        // withCheckedThrowingContinuation bridges a callback-based API
        // into async/await. We "check out" a continuation, call the old
        // API, and "resume" the continuation with the result. Swift
        // verifies at runtime that we resume exactly once.
        do {
            let representation = try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<QLThumbnailRepresentation, Error>) in
                generator.generateBestRepresentation(for: request) { thumbnail, error in
                    if let thumbnail {
                        continuation.resume(returning: thumbnail)
                    } else {
                        continuation.resume(throwing: error ?? ThumbnailError.generationFailed)
                    }
                }
            }
            return representation.nsImage
        } catch {
            return nil
        }
    }

    private enum ThumbnailError: Error {
        case generationFailed
    }
}
