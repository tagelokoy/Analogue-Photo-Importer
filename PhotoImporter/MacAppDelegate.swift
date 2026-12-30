#if os(macOS)
import AppKit
import CoreServices

/// Starts the inbox, and keeps the app in the menu bar when its window is closed.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Lets automated tests start with prepared folders.
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["PHOTOIMPORTER_STORAGE"] { SavedFolder.storage.choose(URL(filePath: path)) }
        if let path = environment["PHOTOIMPORTER_INBOX"] { InboxModel.shared.inbox.choose(URL(filePath: path)) }
        #endif

        if wasStartedAtLogin {
            // Only the menu bar icon, no window in the way.
            NSApp.setActivationPolicy(.accessory)
            DispatchQueue.main.async {
                NSApp.windows.filter(\.canBecomeMain).forEach { $0.close() }
            }
        }
        InboxModel.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private var wasStartedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}
#endif
