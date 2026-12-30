import Foundation
import Testing
@testable import PhotoImporter

/// Stands in for Photos and notes what it is given.
private actor FakePhotos {
    var names: [String] = []
    var failing: Set<String> = []

    init(failing: Set<String> = []) { self.failing = failing }

    func receive(_ file: URL) throws {
        if failing.contains(file.lastPathComponent) { throw CocoaError(.fileReadCorruptFile) }
        names.append(file.lastPathComponent)
    }
}

struct ImportTests {
    private func jobs(_ card: TemporaryFolder) async throws -> [ImportJob] {
        try await CardScanner.scan(card.url).items.map { ImportJob(item: $0, destination: $0.kind.defaultDestination) }
    }

    @Test func sendsEveryFileToTheRightPlace() async throws {
        let card = try TemporaryFolder(), storage = try TemporaryFolder(), other = try TemporaryFolder()
        try makeCard(in: card)
        let cardBefore = card.contents()
        let photos = FakePhotos()
        let log = ImportLog(file: other.url.appendingPathComponent("logg.txt"))
        let engine = ImportEngine(cardFolder: card.url, storageFolder: storage.url, log: log) { file, _ in try await photos.receive(file) }

        let report = await engine.run(try await jobs(card)) { _ in }

        #expect(report.isComplete)
        #expect(report.toPhotos == 3)
        #expect(report.toStorage == 5)
        #expect(await photos.names == ["DSCF0001.JPG", "DSCF0002.JPG", "DSCF0003.MOV"])

        let day = Date().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        #expect(storage.contents() == [
            "ColorLab/Footage/\(day)/DSCF0004.MOV", "ColorLab/Footage/\(day)/DSCF0005.MOV",
            "ColorLab/Footage/\(day)/DSCF0006.MOV",
            "RAF/\(day)/DSCF0001.RAF", "RAF/\(day)/DSCF0002.RAF",
        ])
        #expect(card.contents() == cardBefore)
        #expect(FileManager.default.contentsEqual(
            atPath: card.url.appendingPathComponent("DCIM/100_FUJI/DSCF0001.RAF").path,
            andPath: storage.url.appendingPathComponent("RAF/\(day)/DSCF0001.RAF").path
        ))

        // A fresh reading of the log recognises every file.
        let reloaded = await ImportLog(file: other.url.appendingPathComponent("logg.txt")).importedKeys()
        let items = try await CardScanner.scan(card.url).items
        #expect(items.allSatisfy { reloaded.contains($0.logKey) })

        // Doing it again must not make duplicates in storage.
        let again = await engine.run(try await jobs(card).filter { $0.destination == .storage }) { _ in }
        #expect(again.alreadyInStorage == 5)
        #expect(storage.contents().count == 5)
    }

    @Test func oneFailureDoesNotStopTheRest() async throws {
        let card = try TemporaryFolder(), storage = try TemporaryFolder(), other = try TemporaryFolder()
        try makeCard(in: card)
        let photos = FakePhotos(failing: ["DSCF0001.JPG"])
        let log = ImportLog(file: other.url.appendingPathComponent("logg.txt"))
        let engine = ImportEngine(cardFolder: card.url, storageFolder: storage.url, log: log) { file, _ in try await photos.receive(file) }

        let report = await engine.run(try await jobs(card)) { _ in }

        #expect(report.failures.map(\.name) == ["DSCF0001.JPG"])
        #expect(!report.isComplete)
        #expect(report.toPhotos == 2)
        #expect(report.toStorage == 5)
        // The failed file is offered again.
        let keys = await log.importedKeys()
        #expect(keys.count == 7)
        #expect(!keys.contains { $0.hasPrefix("DSCF0001.JPG") })
    }

    @Test func stopsWhenTheStorageDiskDisappears() async throws {
        let card = try TemporaryFolder(), other = try TemporaryFolder()
        try makeCard(in: card)
        let missing = other.url.appendingPathComponent("frakoblet")
        let engine = ImportEngine(cardFolder: card.url, storageFolder: missing, log: ImportLog(file: other.url.appendingPathComponent("logg.txt"))) { _, _ in }
        let report = await engine.run(try await jobs(card)) { _ in }
        #expect(report.stoppedReason != nil)
        #expect(report.notStarted == 8)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test func cancellingLeavesNoHalfFiles() async throws {
        let card = try TemporaryFolder(), storage = try TemporaryFolder(), other = try TemporaryFolder()
        try makeCard(in: card)
        let engine = ImportEngine(cardFolder: card.url, storageFolder: storage.url, log: ImportLog(file: other.url.appendingPathComponent("logg.txt"))) { _, _ in }
        let raw = try await jobs(card).filter { $0.item.kind == .raw }
        let task = Task {
            await engine.run(raw) { progress in
                // Stop in the middle of the first file.
                if progress.copiedBytes > 0 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let report = await task.value
        #expect(report.wasCancelled)
        #expect(report.notStarted == 2)
        #expect(storage.contents().isEmpty)
    }

    @Test func neverOverwritesADifferentFile() throws {
        let source = try TemporaryFolder(), target = try TemporaryFolder()
        let old = try target.file("DSCF0001.RAF", Data("gammel".utf8))
        let new = try source.file("DSCF0001.RAF", Data("nyere!".utf8))
        let outcome = try VerifiedCopy.copy(new, intoFolder: target.url)
        #expect(outcome == .copied(target.url.appendingPathComponent("DSCF0001-2.RAF")))
        #expect(try Data(contentsOf: old) == Data("gammel".utf8))
        #expect(try VerifiedCopy.copy(new, intoFolder: target.url) == .alreadyThere(target.url.appendingPathComponent("DSCF0001-2.RAF")))
    }
}
