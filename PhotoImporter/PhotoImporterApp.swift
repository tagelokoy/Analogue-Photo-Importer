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
    @State private var edge = EdgeState()

    var body: some View {
        TabView(selection: $page) {
            Tab("Fujifilm", systemImage: "camera", value: Page.fujifilm) {
                FujifilmView(edge: edge)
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
        #if os(iOS)
        .overlay { EdgeEffect(state: edge) }
        #endif
        #if DEBUG && os(iOS)
        .onAppear { showEdgeForScreenshot() }
        #endif
        #if DEBUG && os(macOS)
        .onAppear {
            if ProcessInfo.processInfo.environment["PHOTOIMPORTER_INBOX"] != nil { page = .inbox }
        }
        #endif
    }

    #if DEBUG && os(iOS)
    /// Lets automated tests take pictures of the edge, for example with
    /// PHOTOIMPORTER_EDGE=importing:right.
    private func showEdgeForScreenshot() {
        guard let value = ProcessInfo.processInfo.environment["PHOTOIMPORTER_EDGE"] else { return }
        let parts = value.split(separator: ":").map(String.init)
        edge.port = parts.last.flatMap(PortSide.init) ?? .bottom
        let progress = EdgeProgress([MediaKind.photo, .raw, .logVideo].map { (Int64(100), $0.color) })
        Task {
            switch parts.first {
            case "reading":
                // Keeps restarting, so any picture catches the sweep.
                while true {
                    edge.show(EdgeSnapshot(phase: .away))
                    edge.show(EdgeSnapshot(phase: .reading, title: "Minnekort tilkoblet", detail: "Leser filene …"))
                    try? await Task.sleep(for: .seconds(0.75))
                }
            case "importing":
                edge.show(EdgeSnapshot(phase: .importing, title: "31 av 51", detail: "DSCF0031.RAF", progress: 0.55, segments: progress.segments))
            case "finished":
                while true {
                    edge.show(EdgeSnapshot(phase: .away))
                    edge.show(EdgeSnapshot(phase: .finished, title: "Alt er importert", detail: "Kortet kan tas ut", progress: 1, segments: progress.segments))
                    try? await Task.sleep(for: .seconds(4))
                }
            default:
                break
            }
        }
    }
    #endif
}
