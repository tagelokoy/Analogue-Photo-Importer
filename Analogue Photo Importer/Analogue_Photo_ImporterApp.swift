//
//  Analogue_Photo_ImporterApp.swift
//  Analogue Photo Importer
//
//  Created by Tage Lokøy on 30/04/2026.
//

import SwiftUI

@main
struct Analogue_Photo_ImporterApp: App {
    // @FocusedValue reads from the focused view's advertised values.
    // ContentView publishes .openFolderAction via .focusedSceneValue,
    // and we pick it up here to wire it to the menu command.
    @FocusedValue(\.openFolderAction) private var openFolderAction

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 720, height: 540)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder...") {
                    openFolderAction?()
                }
                .keyboardShortcut("o")
                .disabled(openFolderAction == nil)
            }
        }

        // Settings adds a "Settings..." item to the app menu and
        // wires up ⌘, automatically. On macOS 13+ the menu reads
        // "Settings..."; on older macOS it says "Preferences...".
        Settings {
            PreferencesView()
        }
    }
}
