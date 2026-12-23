#if os(iOS)
import UIKit
#else
import Foundation
#endif

/// Keeps the device awake during an import. iPadOS pauses apps when the
/// screen locks, which would stop the copying.
final class ScreenAwake {
    #if os(iOS)
    init() { UIApplication.shared.isIdleTimerDisabled = true }
    func end() { UIApplication.shared.isIdleTimerDisabled = false }
    #else
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .idleSystemSleepDisabled],
        reason: "Importerer filer"
    )
    func end() { ProcessInfo.processInfo.endActivity(activity) }
    #endif
}
