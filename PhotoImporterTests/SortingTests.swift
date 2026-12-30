import Foundation
import Testing
@testable import PhotoImporter

struct SortingTests {
    @Test(arguments: [
        ("vanlig", MediaKind.video),
        ("hlg", .logVideo),
        ("flog", .logVideo),
        ("flog2", .logVideo),
        ("umerket", .unknownVideo),
        ("ukjentmodus", .unknownVideo),
    ])
    func classifiesVideoByRecordingMode(name: String, expected: MediaKind) throws {
        #expect(MediaKind.classify(try fixture(name)) == expected)
    }

    @Test func classifiesByExtension() {
        func kind(_ name: String) -> MediaKind? { MediaKind.classify(URL(filePath: "/x/\(name)")) }
        #expect(kind("A.JPG") == .photo)
        #expect(kind("A.HIF") == .photo)
        #expect(kind("A.RAF") == .raw)
        #expect(kind("A.DAT") == nil)
    }

    /// Damaged files must not crash or be mistaken for ordinary video.
    @Test func survivesDamagedVideo() throws {
        let folder = try TemporaryFolder()
        let original = try Data(contentsOf: fixture("flog"))
        for length in stride(from: 0, to: original.count, by: 97) {
            let file = try folder.file("kutt-\(length).mov", original.prefix(length))
            let kind = MediaKind.classify(file)
            #expect(kind == .unknownVideo || kind == .logVideo)
        }
        let noise = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        #expect(MediaKind.classify(try folder.file("støy.mov", noise)) == .unknownVideo)
        let endless = Data([0, 0, 0, 1]) + Data("mdat".utf8) + Data(repeating: 0xFF, count: 8)
        #expect(MediaKind.classify(try folder.file("stor.mov", endless)) == .unknownVideo)
    }

    @Test func scansWholeCard() async throws {
        let card = try TemporaryFolder()
        try makeCard(in: card)
        let result = try await CardScanner.scan(card.url)
        let counts = Dictionary(grouping: result.items, by: \.kind).mapValues(\.count)
        #expect(counts == [.photo: 2, .raw: 2, .video: 1, .logVideo: 2, .unknownVideo: 1])
        #expect(result.ignoredCount == 1)
        #expect(result.unreadable.isEmpty)
    }
}
