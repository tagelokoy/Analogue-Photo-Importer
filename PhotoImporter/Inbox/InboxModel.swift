#if os(macOS)
import AppKit
import Foundation
import Observation
import ServiceManagement

/// Empties the inbox every 15 minutes, and right away when a disk is plugged in.
@Observable
final class InboxModel {
    static let shared = InboxModel()

    enum Status: Equatable {
        case idle
        case moving(String)
        case waiting(String)
        case failed(String)
    }

    let inbox = SavedFolder(key: "inboxFolder")
    let storage = SavedFolder.storage

    private(set) var status = Status.idle
    private(set) var failures: [ImportFailure] = []
    private(set) var lastRun: Date?
    private(set) var lastMoved: Int?
    private(set) var startsAtLogin = SMAppService.mainApp.status == .enabled
    var errorMessage: String?

    private var schedule: Task<Void, Never>?
    private var isRunning = false

    private static let interval = Duration.seconds(15 * 60)

    var isSetUp: Bool { inbox.name != nil && storage.name != nil }

    var statusText: String {
        switch status {
        case .moving(let name): return "Flytter \(name)"
        case .waiting(let reason): return reason
        case .failed(let reason): return reason
        case .idle:
            guard isSetUp else { return "Innboksen er ikke satt opp" }
            guard let lastRun else { return "Har ikke sjekket ennå" }
            let time = lastRun.formatted(date: .omitted, time: .shortened)
            if let lastMoved, lastMoved > 0 { return "Flyttet \(lastMoved) filer kl. \(time)" }
            return "Tom kl. \(time)"
        }
    }

    var symbol: String {
        switch status {
        case .moving: "arrow.down.circle"
        case .failed: "exclamationmark.triangle"
        case .idle, .waiting: "tray.and.arrow.down"
        }
    }

    func start() {
        guard schedule == nil else { return }
        schedule = Task {
            while !Task.isCancelled {
                await emptyInbox()
                try? await Task.sleep(for: Self.interval)
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in await InboxModel.shared.emptyInbox() }
        }
    }

    func emptyInbox() async {
        guard isSetUp, !isRunning else { return }
        isRunning = true
        defer { isRunning = false }

        inbox.reconnect()
        storage.reconnect()
        guard let inboxAccess = inbox.access, inbox.isAvailable else {
            status = .failed("Fant ikke innboksen")
            return
        }
        guard let storageAccess = storage.access, storage.isAvailable else {
            // Normal when the disk is unplugged. The files wait in iCloud.
            status = .waiting("Venter på disken")
            return
        }

        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Tømmer innboksen")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        let (names, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let updates = Task {
            for await name in names { status = .moving(name) }
        }
        do {
            let report = try await InboxMover.run(inbox: inboxAccess.url, storage: storageAccess.url) { continuation.yield($0) }
            continuation.finish()
            await updates.value
            failures = report.failures
            lastMoved = report.moved
            lastRun = Date()
            status = report.failures.isEmpty ? .idle : .failed("\(report.failures.count) filer ble ikke flyttet")
        } catch {
            continuation.finish()
            await updates.value
            status = .failed(error.localizedDescription)
        }
    }

    func setStartsAtLogin(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            errorMessage = error.localizedDescription
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }
}
#endif
