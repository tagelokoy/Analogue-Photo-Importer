import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import PhotoImporter

final class BundleMarker {}

func fixture(_ name: String) throws -> URL {
    guard let url = Bundle(for: BundleMarker.self).url(forResource: name, withExtension: "mov") else {
        throw CocoaError(.fileNoSuchFile)
    }
    return url
}

/// A throwaway folder that is removed when the test is done.
final class TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ path: String, _ data: Data = Data("innhold".utf8)) throws -> URL {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return file
    }

    /// Every visible and hidden file, as paths relative to the folder.
    func contents() -> [String] {
        let all = FileManager.default.enumerator(atPath: url.path)?.allObjects as? [String] ?? []
        return all.filter {
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: url.appendingPathComponent($0).path, isDirectory: &isFolder)
            return !isFolder.boolValue
        }.sorted()
    }
}

func jpegData() throws -> Data {
    let context = CGContext(
        data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.setFillColor(CGColor(red: 0.8, green: 0.4, blue: 0.1, alpha: 1))
    context.fill(CGRect(x: 8, y: 8, width: 30, height: 20))
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

/// A card like the one from an X-T5: pairs, all kinds of video, index files.
func makeCard(in folder: TemporaryFolder) throws {
    _ = try folder.file("DCIM/100_FUJI/DSCF0001.JPG", jpegData())
    _ = try folder.file("DCIM/100_FUJI/DSCF0001.RAF", Data(repeating: 7, count: 9_000_000))
    _ = try folder.file("DCIM/100_FUJI/DSCF0002.JPG", jpegData())
    _ = try folder.file("DCIM/100_FUJI/DSCF0002.RAF", Data(repeating: 8, count: 9_000_000))
    _ = try folder.file("DCIM/101_FUJI/DSCF0003.MOV", Data(contentsOf: fixture("vanlig")))
    _ = try folder.file("DCIM/101_FUJI/DSCF0004.MOV", Data(contentsOf: fixture("flog")))
    _ = try folder.file("DCIM/101_FUJI/DSCF0005.MOV", Data(contentsOf: fixture("flog2")))
    _ = try folder.file("DCIM/101_FUJI/DSCF0006.MOV", Data(contentsOf: fixture("umerket")))
    _ = try folder.file("DCIM/101_FUJI/._DSCF0004.MOV")
    _ = try folder.file("MISC/INDEX.DAT")
}
