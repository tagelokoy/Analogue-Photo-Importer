import SwiftUI

@main
struct PhotoImporterApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Photo Importer", id: MainWindow.id) {
            MainWindow()
        }
        .defaultSize(width: 760, height: 640)

        MenuBarExtra {
            InboxMenu()
        } label: {
            Label("Photo Importer", systemImage: InboxModel.shared.symbol)
        }
    }
    #else
    var body: some Scene {
        WindowGroup {
            MainWindow()
        }
    }
    #endif
}

struct MainWindow: View {
    static let id = "main"

    private enum Page { case fujifilm, analog, inbox }

    @State private var page = Page.fujifilm

    var body: some View {
        TabView(selection: $page) {
            Tab("Fujifilm", systemImage: "camera", value: Page.fujifilm) {
                FujifilmView()
            }
            Tab("Analog", systemImage: "film", value: Page.analog) {
                AnalogView()
            }
            #if os(macOS)
            Tab("Innboks", systemImage: "tray.and.arrow.down", value: Page.inbox) {
                InboxView()
            }
            #endif
        }
        #if DEBUG && os(macOS)
        .onAppear {
            if ProcessInfo.processInfo.environment["PHOTOIMPORTER_INBOX"] != nil { page = .inbox }
        }
        #endif
    }
}
