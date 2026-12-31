#if os(iOS)
import AVFoundation
import Foundation
import ImageCaptureCore
import Observation

/// Listens for cameras and card readers through ImageCaptureCore, and writes
/// down everything that happens.
///
/// Apple's documentation does not say what iPadOS reports for a card in a
/// reader, so this is an experiment: the log shows what this iPad does.
@Observable
final class CameraDetector: NSObject {
    private(set) var lines: [String] = []
    private(set) var deviceName: String?
    private(set) var isRunning = false

    @ObservationIgnored private var browser: ICDeviceBrowser?
    @ObservationIgnored private var externalStorage: Task<Void, Never>?

    /// Starts by itself only after the person has run the test once, so the
    /// app does not ask for access to cameras out of the blue.
    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "cameraDetectorEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "cameraDetectorEnabled") }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        Self.isEnabled = true
        log("Starter. iPadOS \(ProcessInfo.processInfo.operatingSystemVersionString)")

        let browser = ICDeviceBrowser()
        browser.delegate = self
        self.browser = browser
        log("Tilgang før: \(browser.contentsAuthorizationStatus.rawValue)")
        browser.requestContentsAuthorization { status in
            Task { @MainActor in self.log("Tilgang etter spørsmål: \(status.rawValue)") }
        }
        browser.start()
        log("Lytter etter enheter")
        watchExternalStorage()
    }

    func log(_ text: String) {
        let time = Date().formatted(.dateTime.hour().minute().second())
        lines.append("\(time)  \(text)")
    }

    /// A second way in, meant for recording video to a disk.
    private func watchExternalStorage() {
        guard AVExternalStorageDeviceDiscoverySession.isSupported,
              let session = AVExternalStorageDeviceDiscoverySession.shared else {
            log("Ekstern lagring: støttes ikke på denne enheten")
            return
        }
        log("Ekstern lagring: støttes")
        externalStorage = Task {
            var known: [String] = []
            while !Task.isCancelled {
                let names = session.externalStorageDevices.map { $0.displayName ?? "uten navn" }
                if names != known {
                    log("Ekstern lagring: \(names.isEmpty ? "ingen" : names.joined(separator: ", "))")
                    known = names
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func found(_ device: ICDevice) {
        let name = device.name ?? "uten navn"
        deviceName = name
        log("FANT: \(name), type \(device.type.rawValue), tilkobling \(device.transportType ?? "ukjent")")
        guard let camera = device as? ICCameraDevice else { return }

        device.delegate = self
        device.requestOpenSession(options: nil) { error in
            Task { @MainActor in
                if let error {
                    self.log("Kunne ikke åpne: \(error.localizedDescription)")
                } else {
                    self.log("Åpnet \(name)")
                    await self.inspect(camera)
                }
            }
        }
    }

    /// Waits for the file list, then tries to read a bit of one file.
    private func inspect(_ camera: ICCameraDevice) async {
        for second in 1...20 {
            try? await Task.sleep(for: .seconds(1))
            let percent = camera.contentCatalogPercentCompleted
            if percent >= 100 || second == 20 {
                log("Filliste: \(percent) % etter \(second) s")
                break
            }
        }
        let files = (camera.mediaFiles ?? []).compactMap { $0 as? ICCameraFile }
        log("Filer: \(files.count)")
        let kinds = Dictionary(grouping: files) { (($0.name ?? "") as NSString).pathExtension.uppercased() }
        log("Typer: " + kinds.map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", "))

        for type in ["RAF", "JPG", "MOV"] {
            guard let file = kinds[type]?.first else { continue }
            let name = file.name ?? type
            log("\(name): \(Int64(file.fileSize).formatted(.byteCount(style: .file)))")
            let start = Date()
            file.requestReadData(atOffset: 0, length: 1_048_576) { data, error in
                let milliseconds = Int(Date().timeIntervalSince(start) * 1000)
                let result = error.map { "feilet: \($0.localizedDescription)" }
                    ?? "leste \(data?.count ?? 0) byte på \(milliseconds) ms"
                Task { @MainActor in self.log("\(name): \(result)") }
            }
        }
    }

    private func lost(_ device: ICDevice) {
        log("FJERNET: \(device.name ?? "uten navn")")
        deviceName = nil
    }
}

extension CameraDetector: @preconcurrency ICDeviceBrowserDelegate, @preconcurrency ICDeviceDelegate {
    func deviceBrowser(_ browser: ICDeviceBrowser, didAdd device: ICDevice, moreComing: Bool) {
        found(device)
    }

    func deviceBrowser(_ browser: ICDeviceBrowser, didRemove device: ICDevice, moreGoing: Bool) {
        lost(device)
    }

    func didRemove(_ device: ICDevice) {
        if deviceName != nil { lost(device) }
    }

    func device(_ device: ICDevice, didOpenSessionWithError error: (any Error)?) {}

    func device(_ device: ICDevice, didCloseSessionWithError error: (any Error)?) {
        log("Lukket \(device.name ?? "uten navn")")
    }
}
#endif
