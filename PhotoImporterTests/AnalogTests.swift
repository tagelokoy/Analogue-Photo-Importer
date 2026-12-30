import Foundation
import ImageIO
import Testing
@testable import PhotoImporter

private actor Received {
    var files: [(name: String, date: String?, caption: String?, keywords: [String]?)] = []

    func add(_ file: URL) {
        let iptc = ScanWriter.properties(file)?[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
        files.append((
            file.lastPathComponent,
            ScanWriter.dateTaken(file),
            iptc?[kCGImagePropertyIPTCCaptionAbstract] as? String,
            iptc?[kCGImagePropertyIPTCKeywords] as? [String]
        ))
    }
}

struct AnalogTests {
    @Test func findsRollsAtAnyDepth() async throws {
        let folder = try TemporaryFolder()
        _ = try folder.file("Juni/rull 1/a.jpg")
        _ = try folder.file("Juni/rull 1/b.JPG")
        _ = try folder.file("Juli/rull 2/a.tif")
        _ = try folder.file("Juli/notat.txt")
        let rolls = try await RollScanner.scan(folder.url)
        #expect(rolls.map(\.folder.lastPathComponent) == ["rull 2", "rull 1"])
        #expect(rolls.map(\.scans.count) == [1, 2])
    }

    @Test func writesDateCaptionAndKeywords() async throws {
        let folder = try TemporaryFolder()
        let first = try folder.file("001.jpg", jpegData())
        _ = try folder.file("002.jpg", jpegData())
        let original = try Data(contentsOf: first)

        var roll = try #require(try await RollScanner.scan(folder.url).first)
        roll.name = "Den på Legoland"
        roll.filmStock = "Ilford XP2 Super 400"
        roll.date = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 8, day: 2, hour: 23)))

        let received = Received()
        let result = await RollImporter { file, _ in await received.add(file) }.run(roll) { _ in }

        #expect(result.failures.isEmpty)
        #expect(result.imported.count == 2)
        let files = await received.files
        #expect(files.map(\.name) == ["001.jpg", "002.jpg"])
        #expect(files.map(\.date) == ["2026:08:02 12:00:00", "2026:08:02 12:00:01"])
        #expect(files.first?.caption == "Den på Legoland – Ilford XP2 Super 400")
        #expect(files.first?.keywords == ["analog", "Ilford XP2 Super 400"])
        #expect(try Data(contentsOf: first) == original)
    }
}
