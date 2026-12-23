import SwiftUI

@main
struct BildesluseApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Fujifilm", systemImage: "camera") {
                    FujifilmView()
                }
                Tab("Analog", systemImage: "film") {
                    AnalogView()
                }
            }
        }
        #if os(macOS)
        .defaultSize(width: 760, height: 640)
        #endif
    }
}
