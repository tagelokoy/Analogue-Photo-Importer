//
//  ContentView.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 30/04/2026.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - FocusedValue key

private struct OpenFolderActionKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var openFolderAction: (() -> Void)? {
        get { self[OpenFolderActionKey.self] }
        set { self[OpenFolderActionKey.self] = newValue }
    }
}

// MARK: - ContentView

struct ContentView: View {
    @State private var rolls: [Roll] = []
    @State private var scanError: String?
    @State private var isTargeted = false
    @State private var selectedRollID: Roll.ID?

    @AppStorage("lastFilmStock") private var lastFilmStock = ""
    @AppStorage("lastShootDateInterval") private var lastShootDateInterval: Double = 0

    var body: some View {
        Group {
            if rolls.isEmpty {
                welcomeView
            } else {
                rollBrowserView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.clear,
                    style: StrokeStyle(lineWidth: 3, dash: [8, 4])
                )
                .padding(8)
        )
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
        .focusedSceneValue(\.openFolderAction, showOpenPanel)
    }

    // MARK: - Welcome view

    private var welcomeView: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text("Analogue Photo Importer")
                .font(.largeTitle)
                .fontWeight(.semibold)

            Text("Drop a folder of scanned rolls here to get started")
                .font(.title3)
                .foregroundStyle(.secondary)

            if let error = scanError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .padding(.top, 8)
            }

            Spacer()

            Text("Or use File → Open (⌘O)")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 12)
        }
    }

    // MARK: - Roll browser (sidebar + detail)

    // NavigationSplitView is macOS's standard two-column layout — the same
    // pattern used by Mail, Notes, and Finder. The sidebar shows a list;
    // the detail pane shows whatever is selected. SwiftUI manages column
    // sizing and the collapse/expand toggle automatically.
    private var rollBrowserView: some View {
        NavigationSplitView {
            // SIDEBAR
            VStack(alignment: .leading, spacing: 0) {
                // Header with roll/photo counts
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(rolls.count) roll\(rolls.count == 1 ? "" : "s")")
                        .font(.headline)
                    Text("\(totalPhotoCount) photos")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)

                Divider()

                // Roll list with per-row delete buttons.
                // .onDelete hooks up the keyboard Delete key;
                // the X button provides a mouse-friendly alternative.
                List(selection: $selectedRollID) {
                    ForEach($rolls) { $roll in
                        HStack {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(roll.displayName)
                                    Text("\(roll.photoCount) photos")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "film")
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button {
                                removeRoll(id: roll.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Remove this roll")
                        }
                        .tag(roll.id)
                    }
                    .onDelete { offsets in
                        removeRolls(at: offsets)
                    }
                }

                Divider()

                // Bottom actions: add more rolls, or clear everything
                HStack {
                    Button {
                        showOpenPanel()
                    } label: {
                        Label("Add Rolls", systemImage: "plus.circle")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        reset()
                    } label: {
                        Label("Clear All", systemImage: "trash")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Remove all rolls and start over")
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
        } detail: {
            // $rolls[index] gives a Binding<Roll> — a two-way connection
            // so RollDetailView can edit the roll's metadata and have
            // changes reflected here (e.g. sidebar shows updated name).
            if let index = rolls.firstIndex(where: { $0.id == selectedRollID }) {
                RollDetailView(roll: $rolls[index])
            } else {
                ContentUnavailableView(
                    "Select a Roll",
                    systemImage: "film",
                    description: Text("Choose a roll from the sidebar to see its photos")
                )
            }
        }
    }

    private var totalPhotoCount: Int {
        rolls.reduce(0) { $0 + $1.photoCount }
    }

    // MARK: - Folder opening

    private func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Choose folders containing scanned rolls"
        panel.prompt = "Add"

        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            acceptFolder(url)
        }
    }

    // MARK: - Drop handling

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
            guard let data = data as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil, isAbsolute: true) else {
                return
            }

            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                return
            }

            DispatchQueue.main.async {
                acceptFolder(url)
            }
        }

        return true
    }

    // MARK: - Scanning

    /// Scans a folder recursively and appends any discovered rolls
    /// to the workspace. Additive — doesn't replace existing rolls.
    private func acceptFolder(_ url: URL) {
        scanError = nil
        print("📂 Scanning folder: \(url.path)")

        Task {
            do {
                var detected = try FolderScanner.scan(folder: url)

                // Skip rolls whose folder is already in the workspace,
                // so dropping the same folder twice doesn't duplicate.
                let existingPaths = Set(rolls.map(\.folderURL.path))
                detected.removeAll { existingPaths.contains($0.folderURL.path) }

                let defaultDate = lastShootDateInterval > 0
                    ? Date(timeIntervalSince1970: lastShootDateInterval)
                    : Date()
                for i in detected.indices {
                    detected[i].filmStock = lastFilmStock
                    detected[i].shootDate = defaultDate
                }

                rolls.append(contentsOf: detected)

                // Auto-select the first new roll if nothing is selected
                if selectedRollID == nil {
                    selectedRollID = detected.first?.id
                }

                if detected.isEmpty && rolls.isEmpty {
                    scanError = "No image files found in this folder."
                } else if !detected.isEmpty {
                    print("✅ Added \(detected.count) roll(s), workspace now has \(rolls.count) total")
                }
            } catch {
                scanError = "Scan failed: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Roll removal

    private func removeRoll(id: Roll.ID) {
        let wasSelected = selectedRollID == id
        rolls.removeAll { $0.id == id }
        if wasSelected {
            selectedRollID = rolls.first?.id
        }
    }

    /// Called by .onDelete — handles Delete key presses in the list.
    private func removeRolls(at offsets: IndexSet) {
        let removedIDs = Set(offsets.map { rolls[$0].id })
        rolls.remove(atOffsets: offsets)
        if let selected = selectedRollID, removedIDs.contains(selected) {
            selectedRollID = rolls.first?.id
        }
    }

    private func reset() {
        rolls = []
        scanError = nil
        selectedRollID = nil
    }
}

#Preview {
    ContentView()
}
