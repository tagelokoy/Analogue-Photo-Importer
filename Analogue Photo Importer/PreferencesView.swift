//
//  PreferencesView.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 10/05/2026.
//

import SwiftUI

/// The app's settings window, opened via ⌘, or the Settings menu item.
///
/// All values here use @AppStorage, which reads/writes UserDefaults
/// automatically. Any view in the app can read the same keys to pick
/// up the user's preferences — no manual synchronization needed.
struct PreferencesView: View {
    @AppStorage("albumName") private var albumName = "Analogue"
    @AppStorage("defaultKeywords") private var defaultKeywords = "analogue"
    @AppStorage("outputFolderPath") private var outputFolderPath = ""

    // Film stocks stored as a newline-separated string. Both this
    // view and RollDetailView read the same @AppStorage key, so
    // edits here appear in the roll form immediately.
    @AppStorage("favoriteFilmStocks") private var filmStocksText = Self.defaultFilmStocksText

    static let defaultFilmStocksText = """
    Kodak Portra 400
    Kodak Portra 160
    Kodak Portra 800
    Kodak Gold 200
    Kodak Ultramax 400
    Kodak Ektar 100
    Kodak ColorPlus 200
    Kodak Tri-X 400
    Fuji Superia 400
    Fuji C200
    Ilford HP5 Plus 400
    Ilford Delta 3200
    Ilford FP4 Plus 125
    CineStill 800T
    """

    var body: some View {
        // Form on macOS renders as a two-column layout: labels on the
        // left, controls on the right. It's the standard look for
        // settings windows (same as System Settings uses internally).
        Form {
            // MARK: - Import settings
            Section("Import") {
                TextField("Album name:", text: $albumName)
                TextField("Default keywords:", text: $defaultKeywords)
                Text("Comma-separated. Applied to all imported photos.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // MARK: - Film stocks
            Section("Favorite Film Stocks") {
                // TextEditor is SwiftUI's multi-line text field.
                // One stock per line keeps the data model trivially
                // simple — no JSON encoding, no custom types.
                TextEditor(text: $filmStocksText)
                    .font(.body.monospaced())
                    .frame(height: 180)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .background(.background)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(.separator)
                    )

                HStack {
                    Text("One per line. These appear in the film stock picker.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to Defaults") {
                        filmStocksText = Self.defaultFilmStocksText
                    }
                    .font(.caption)
                }
            }

            // MARK: - Output
            Section("Output") {
                HStack {
                    TextField(
                        "Output folder:",
                        text: .constant(outputFolderDisplay),
                        prompt: Text("Next to source folder")
                    )
                    .disabled(true)

                    Button("Choose...") {
                        chooseOutputFolder()
                    }

                    if !outputFolderPath.isEmpty {
                        Button("Reset") {
                            outputFolderPath = ""
                        }
                    }
                }
                Text("Where edited copies are saved. Leave empty to save next to the source folder.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
    }

    // MARK: - Helpers

    private var outputFolderDisplay: String {
        if outputFolderPath.isEmpty { return "" }
        return URL(fileURLWithPath: outputFolderPath).lastPathComponent
    }

    private func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder for edited copies"
        panel.prompt = "Select"

        if panel.runModal() == .OK, let url = panel.url {
            outputFolderPath = url.path
        }
    }

    /// Parses the newline-separated text into a clean array.
    /// Other views can call this with the same @AppStorage value.
    static func parseFilmStocks(from text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
