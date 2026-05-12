//
//  RollDetailView.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 07/05/2026.
//

import SwiftUI

/// Shows a contact-sheet grid of thumbnails for a single roll,
/// plus the metadata form (name, date, film stock).
///
/// Hover-zoom is handled here (not in ThumbnailView) so the zoomed
/// preview is an overlay on the grid — guaranteed to draw on top of
/// every cell, regardless of LazyVGrid's internal drawing order.
struct RollDetailView: View {
    // @Binding gives us a two-way connection to the Roll in
    // ContentView's array. Edits here update the source of truth.
    @Binding var roll: Roll

    @State private var hoveredPhotoURL: URL?
    @State private var hoveredCellFrame: CGRect = .zero
    @State private var zoomedImage: NSImage?

    // @AppStorage reads/writes UserDefaults under the given key.
    // When the user sets a film stock, we save it here so the next
    // roll (or next app launch) starts with that value pre-filled.
    @AppStorage("lastFilmStock") private var lastFilmStock = ""
    @AppStorage("lastShootDateInterval") private var lastShootDateInterval: Double = 0

    // Same @AppStorage key as PreferencesView. When the user edits
    // the list in Settings, this view picks up the change automatically.
    @AppStorage("favoriteFilmStocks") private var filmStocksText = PreferencesView.defaultFilmStocksText

    private static let hoverScale: CGFloat = 2.5

    private let columns = [
        GridItem(.adaptive(minimum: ThumbnailView.cellSize), spacing: 8)
    ]

    var body: some View {
        HStack(spacing: 0) {
            // MARK: - Main area: contact-sheet grid
            ScrollView {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(roll.photos, id: \.self) { photoURL in
                        ThumbnailView(photoURL: photoURL)
                            .onHover { hovering in
                                hoveredPhotoURL = hovering ? photoURL : nil
                            }
                            .background {
                                GeometryReader { geo in
                                    Color.clear
                                        .preference(
                                            key: CellFramePreference.self,
                                            value: hoveredPhotoURL == photoURL
                                                ? geo.frame(in: .named("grid"))
                                                : nil
                                        )
                                }
                            }
                    }
                }
                .coordinateSpace(name: "grid")
                .onPreferenceChange(CellFramePreference.self) { frame in
                    if let frame {
                        hoveredCellFrame = frame
                    }
                }
                .overlay {
                    if hoveredPhotoURL != nil {
                        zoomedPreview
                            .position(
                                x: hoveredCellFrame.midX,
                                y: hoveredCellFrame.midY
                            )
                            .allowsHitTesting(false)
                    }
                }
                .animation(.spring(duration: 0.2), value: hoveredPhotoURL != nil)
                .padding()
            }

            Divider()

            // MARK: - Right panel: metadata & actions (always visible)
            metadataSidebar
                .frame(width: 260)
        }
        .task(id: hoveredPhotoURL) {
            guard let url = hoveredPhotoURL else {
                zoomedImage = nil
                return
            }
            let size = ThumbnailView.cellSize * Self.hoverScale
            zoomedImage = await ThumbnailService.generateThumbnail(for: url, size: size)
        }
        .onChange(of: roll.filmStock) { _, newValue in
            if !newValue.isEmpty { lastFilmStock = newValue }
        }
        .onChange(of: roll.shootDate) { _, newValue in
            lastShootDateInterval = newValue.timeIntervalSince1970
        }
    }

    // MARK: - Metadata sidebar

    private var metadataSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Roll identity
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Roll name", text: $roll.name, prompt: Text("Den med Mitsubishi"))
                        .font(.title2)
                        .fontWeight(.semibold)
                        .textFieldStyle(.plain)

                    Label(roll.folderName, systemImage: "folder")
                        .font(.caption)
                        .foregroundStyle(.tertiary)

                    Text("\(roll.photoCount) photos")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider()

                // Shoot metadata
                VStack(alignment: .leading, spacing: 10) {
                    Text("Shoot details")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    DatePicker(
                        "Date",
                        selection: $roll.shootDate,
                        displayedComponents: .date
                    )

                    HStack {
                        TextField("Film stock", text: $roll.filmStock)
                            .textFieldStyle(.roundedBorder)
                        Menu {
                            ForEach(PreferencesView.parseFilmStocks(from: filmStocksText), id: \.self) { stock in
                                Button(stock) {
                                    roll.filmStock = stock
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.down.circle")
                                .foregroundStyle(.secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help("Common film stocks")
                    }
                }

                Divider()

                // Import settings (moved from Preferences)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Import settings")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    TextField("Album", text: $albumName)
                        .textFieldStyle(.roundedBorder)

                    TextField("Keywords", text: $defaultKeywords)
                        .textFieldStyle(.roundedBorder)
                    Text("Comma-separated. Film stock is added automatically.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Divider()

                // Actions
                exifRewriteSection
                photosImportSection
            }
            .padding()
        }
    }

    // MARK: - EXIF rewrite section

    @AppStorage("outputFolderPath") private var outputFolderPath = ""

    @State private var isRewriting = false
    @State private var rewriteCompleted = 0
    @State private var rewriteTotal = 0

    private var exifRewriteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    rewriteEXIF()
                } label: {
                    Label("Rewrite EXIF Dates", systemImage: "calendar.badge.clock")
                }
                .disabled(!roll.isReadyForRewrite || isRewriting)

                if isRewriting {
                    ProgressView()
                        .controlSize(.small)
                    Text("\(rewriteCompleted)/\(rewriteTotal)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                if !roll.isReadyForRewrite {
                    Text("Enter a roll name first")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Show result after rewrite
            if let result = roll.exifResult {
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            "\(result.successCount) photos rewritten",
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)

                        if result.failureCount > 0 {
                            Label(
                                "\(result.failureCount) failed",
                                systemImage: "xmark.circle.fill"
                            )
                            .foregroundStyle(.red)
                        }

                        Label(
                            result.verificationPassed ? "Verification passed" : "Verification failed",
                            systemImage: result.verificationPassed
                                ? "checkmark.shield.fill" : "xmark.shield.fill"
                        )
                        .foregroundStyle(result.verificationPassed ? .green : .red)

                        // Show verified file details
                        ForEach(result.verificationDetails, id: \.fileName) { check in
                            Text("  \(check.fileName): \(check.actualDate ?? "missing")")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        Label(result.outputFolder.path, systemImage: "folder")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func rewriteEXIF() {
        isRewriting = true
        rewriteCompleted = 0
        rewriteTotal = roll.photoCount

        // Capture @MainActor values before the detached task
        let outputBase = outputFolderPath.isEmpty
            ? nil
            : URL(fileURLWithPath: outputFolderPath)
        let currentRoll = roll

        Task.detached {
            do {
                let result = try EXIFRewriter.rewriteRoll(
                    currentRoll,
                    outputBase: outputBase
                ) { completed, total in
                    // Dispatch UI updates to the main thread.
                    // DispatchQueue.main.async is fine here because
                    // we're inside Task.detached (not on MainActor).
                    DispatchQueue.main.async {
                        rewriteCompleted = completed
                        rewriteTotal = total
                    }
                }
                await MainActor.run {
                    roll.exifResult = result
                    isRewriting = false
                }
            } catch {
                await MainActor.run {
                    print("❌ EXIF rewrite failed: \(error)")
                    isRewriting = false
                }
            }
        }
    }

    // MARK: - Photos import section

    @AppStorage("albumName") private var albumName = "Analogue"
    @AppStorage("defaultKeywords") private var defaultKeywords = "analogue"

    @State private var isImporting = false
    @State private var importError: String?

    /// Whether the roll has been EXIF-rewritten and is ready for Photos import.
    private var isReadyForImport: Bool {
        roll.exifResult != nil
            && roll.exifResult!.failureCount == 0
            && roll.exifResult!.verificationPassed
    }

    private var photosImportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    importToPhotos()
                } label: {
                    Label("Import to Photos", systemImage: "photo.badge.plus")
                }
                .disabled(!isReadyForImport || isImporting)

                if isImporting {
                    ProgressView()
                        .controlSize(.small)
                    Text("Importing…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if roll.exifResult == nil {
                    Text("Rewrite EXIF first")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let error = importError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            // Show result after import
            if let result = roll.importResult {
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            "\(result.importedCount) photos imported",
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)

                        Label(
                            "Album: \(result.albumName)",
                            systemImage: "rectangle.stack"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        if !result.keywords.isEmpty {
                            Label(
                                "Keywords: \(result.keywords.joined(separator: ", "))",
                                systemImage: "tag"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func importToPhotos() {
        guard let exifResult = roll.exifResult else { return }

        isImporting = true
        importError = nil

        // Build the keyword list: default keywords + film stock (if set)
        var keywords = defaultKeywords
            .components(separatedBy: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        if !roll.filmStock.isEmpty {
            keywords.append(roll.filmStock)
        }

        // Capture @MainActor values before entering the detached task.
        // @AppStorage properties live on the MainActor; we read them
        // here (on MainActor) and pass plain values into the closure.
        let album = albumName

        // Run on a background thread — AppleScript blocks while Photos
        // processes the import, which can take several seconds.
        Task.detached {
            do {
                let result = try PhotosImporter.importFolder(
                    exifResult.outputFolder,
                    albumName: album,
                    keywords: keywords
                )
                await MainActor.run {
                    roll.importResult = result
                    isImporting = false
                }
            } catch {
                await MainActor.run {
                    importError = error.localizedDescription
                    isImporting = false
                }
            }
        }
    }

    // MARK: - Zoomed preview

    @ViewBuilder
    private var zoomedPreview: some View {
        let size = ThumbnailView.cellSize * Self.hoverScale
        ZStack {
            if let zoomedImage {
                Image(nsImage: zoomedImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }
}

// MARK: - PreferenceKey

/// Carries the hovered cell's frame up from the grid cell to the
/// grid overlay. PreferenceKey is SwiftUI's child-to-parent data
/// channel — the opposite of environment values (which flow down).
/// Each cell offers its frame (or nil); reduce keeps the non-nil one.
private struct CellFramePreference: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}
