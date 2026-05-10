//
//  ThumbnailView.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 07/05/2026.
//

import SwiftUI

/// Displays a single photo thumbnail in the contact-sheet grid.
///
/// This view is intentionally simple — it loads and displays one
/// thumbnail. All hover-zoom logic lives in RollDetailView, which
/// renders the zoomed preview as an overlay on the grid so it's
/// guaranteed to draw on top of every cell.
struct ThumbnailView: View {
    let photoURL: URL

    static let cellSize: CGFloat = 120

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        ProgressView()
                            .controlSize(.small)
                    }
            }
        }
        .frame(width: Self.cellSize, height: Self.cellSize)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 4))
        // contentShape ensures the entire 120×120 cell responds to
        // hover, even where the image is clipped.
        .contentShape(Rectangle())
        .task {
            image = await ThumbnailService.generateThumbnail(for: photoURL)
        }
    }
}
