import Foundation
import Testing
@testable import PhotoImporter

struct InboxTests {
    @Test func movesOnlyTheAppsOwnFiles() async throws {
        let inbox = try TemporaryFolder(), storage = try TemporaryFolder()
        let raw = Data(repeating: 3, count: 6_000_000)
        _ = try inbox.file("RAF/2026-12-30/DSCF0001.RAF", raw)
        _ = try inbox.file("ColorLab/Footage/2026-12-30/DSCF0002.MOV")
        // None of these may be touched.
        let others = [
            "ColorLab/notat.txt", "ColorLab/annet.mov", "Ferie/film.mov",
            "RAF/2026-12-30/.halvferdig.RAF", "RAF/2026-12-30/liste.txt", "viktig.raf",
        ]
        for path in others { _ = try inbox.file(path) }

        let report = try await InboxMover.run(inbox: inbox.url, storage: storage.url)

        #expect(report.moved == 2)
        #expect(report.failures.isEmpty)
        #expect(storage.contents() == ["ColorLab/Footage/2026-12-30/DSCF0002.MOV", "RAF/2026-12-30/DSCF0001.RAF"])
        #expect(try Data(contentsOf: storage.url.appendingPathComponent("RAF/2026-12-30/DSCF0001.RAF")) == raw)
        #expect(inbox.contents() == others.sorted())
    }

    @Test func keepsFilesWhenTheDiskIsMissing() async throws {
        let inbox = try TemporaryFolder()
        _ = try inbox.file("RAF/2026-12-30/DSCF0001.RAF")
        let missing = inbox.url.deletingLastPathComponent().appendingPathComponent("frakoblet-\(UUID().uuidString)")
        await #expect(throws: InboxMover.MoveError.storageMissing) {
            try await InboxMover.run(inbox: inbox.url, storage: missing)
        }
        #expect(inbox.contents().count == 1)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test func keepsTheOriginalWhenCopyingFails() async throws {
        let inbox = try TemporaryFolder(), storage = try TemporaryFolder()
        _ = try inbox.file("RAF/2026-12-30/DSCF0001.RAF")
        _ = try inbox.file("ColorLab/Footage/2026-12-30/DSCF0002.MOV")
        // A file where the RAF folder should be makes that copy impossible.
        _ = try storage.file("RAF")
        let report = try await InboxMover.run(inbox: inbox.url, storage: storage.url)
        #expect(report.moved == 1)
        #expect(report.failures.map(\.name) == ["DSCF0001.RAF"])
        #expect(inbox.contents() == ["RAF/2026-12-30/DSCF0001.RAF"])
    }

    @Test func handlesFilesAlreadyOnTheDisk() async throws {
        let inbox = try TemporaryFolder(), storage = try TemporaryFolder()
        _ = try inbox.file("RAF/2026-12-30/LIK.RAF", Data("samme".utf8))
        _ = try storage.file("RAF/2026-12-30/LIK.RAF", Data("samme".utf8))
        _ = try inbox.file("RAF/2026-12-30/ULIK.RAF", Data("nyere".utf8))
        let old = try storage.file("RAF/2026-12-30/ULIK.RAF", Data("eldre".utf8))
        let report = try await InboxMover.run(inbox: inbox.url, storage: storage.url)
        #expect(report.moved == 2)
        #expect(inbox.contents().isEmpty)
        #expect(storage.contents() == [
            "RAF/2026-12-30/LIK.RAF", "RAF/2026-12-30/ULIK-2.RAF", "RAF/2026-12-30/ULIK.RAF",
        ])
        #expect(try Data(contentsOf: old) == Data("eldre".utf8))
    }

    @Test func refusesOverlappingFolders() async throws {
        let folder = try TemporaryFolder()
        _ = try folder.file("RAF/2026-12-30/DSCF0001.RAF")
        for storage in [folder.url, folder.url.appendingPathComponent("RAF")] {
            await #expect(throws: InboxMover.MoveError.overlapping) {
                try await InboxMover.run(inbox: folder.url, storage: storage)
            }
        }
        #expect(folder.contents() == ["RAF/2026-12-30/DSCF0001.RAF"])
    }

    @Test func removesOnlyOldEmptyDayFolders() async throws {
        let inbox = try TemporaryFolder(), storage = try TemporaryFolder()
        let old = inbox.url.appendingPathComponent("RAF/2026-12-01"), new = inbox.url.appendingPathComponent("RAF/2026-12-30")
        for folder in [old, new] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -200_000)], ofItemAtPath: old.path)
        _ = try await InboxMover.run(inbox: inbox.url, storage: storage.url)
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: new.path))
    }
}
