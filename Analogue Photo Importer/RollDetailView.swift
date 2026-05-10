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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // MARK: - Roll name (above the grid, always visible)
                rollNameField
                    .padding(.horizontal)
                    .padding(.top)

                // The contact-sheet grid
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(roll.photos, id: \.self) { photoURL in
                        ThumbnailView(photoURL: photoURL)
                            .onHover { hovering in
                                hoveredPhotoURL = hovering ? photoURL : nil
                            }
                            // Each cell reports its frame via a preference
                            // key when it's the hovered cell. The grid reads
                            // this to position the zoomed overlay.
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
                // Named coordinate space so cell frames are measured
                // relative to the grid, matching the overlay's space.
                .coordinateSpace(name: "grid")
                .onPreferenceChange(CellFramePreference.self) { frame in
                    if let frame {
                        hoveredCellFrame = frame
                    }
                }
                // The zoomed preview lives as an overlay on the grid,
                // so it draws on top of every cell unconditionally.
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
                .padding(.horizontal)

                // MARK: - Metadata form (below the grid)
                metadataForm
                    .padding(.horizontal)
                    .padding(.bottom)
            }
        }
        .task(id: hoveredPhotoURL) {
            guard let url = hoveredPhotoURL else {
                zoomedImage = nil
                return
            }
            let size = ThumbnailView.cellSize * Self.hoverScale
            zoomedImage = await ThumbnailService.generateThumbnail(for: url, size: size)
        }
        // Save last-used values whenever they change. .onChange fires
        // each time the bound property updates; we write through to
        // @AppStorage so the values persist across sessions.
        .onChange(of: roll.filmStock) { _, newValue in
            if !newValue.isEmpty { lastFilmStock = newValue }
        }
        .onChange(of: roll.shootDate) { _, newValue in
            lastShootDateInterval = newValue.timeIntervalSince1970
        }
    }

    // MARK: - Roll name field

    private var rollNameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                // The roll name is the star of the show.
                // prompt: is the grey placeholder text shown when empty.
                TextField("Roll name", text: $roll.name, prompt: Text("Den med Mitsubishi"))
                    .font(.title)
                    .fontWeight(.semibold)
                    .textFieldStyle(.plain)

                Spacer()

                Text("\(roll.photoCount) photos")
                    .foregroundStyle(.secondary)
            }

            // Folder name shown as subtitle for reference
            Label(roll.folderName, systemImage: "folder")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Metadata form

    private var metadataForm: some View {
        VStack(alignment: .leading, spacing: 12) {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                // Shoot date
                HStack {
                    Text("Shoot date")
                        .frame(width: 80, alignment: .leading)
                    // DatePicker with .graphical or .field style.
                    // .field is compact — just a text field with
                    // a small calendar popover.
                    DatePicker(
                        "",
                        selection: $roll.shootDate,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                }

                Divider()

                // Film stock with suggestions menu
                HStack {
                    Text("Film stock")
                        .frame(width: 80, alignment: .leading)
                    TextField("Film stock", text: $roll.filmStock)
                        .textFieldStyle(.roundedBorder)
                    // Film stock suggestions from preferences.
                    // Tapping an option fills the text field.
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
            .padding(4)
        }

        // MARK: EXIF rewrite action
        exifRewriteSection
        } // VStack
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

        Task.detached {
            let outputBase = outputFolderPath.isEmpty
                ? nil
                : URL(fileURLWithPath: outputFolderPath)

            do {
                let result = try EXIFRewriter.rewriteRoll(
                    roll,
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
