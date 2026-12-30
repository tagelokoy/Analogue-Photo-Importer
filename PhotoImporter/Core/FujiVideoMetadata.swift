import Foundation

/// Reads the recording mode Fujifilm cameras store in their video files.
///
/// A MOV/MP4 file is a list of "atoms": 4 bytes size, 4 bytes type, content.
/// The `moov` atom holds the metadata, and inside it Fujifilm places a block
/// of maker notes that starts with the text "FUJIFILM". Tag 0x3803 in that
/// block is VideoRecordingMode (as documented by ExifTool).
///
/// Only `moov` is read, never the video data, so this is fast even for
/// files of many gigabytes.
nonisolated enum FujiVideoMetadata {
    enum RecordingMode: UInt32, Sendable {
        case normal = 0x00
        case fLog = 0x10
        case hlg = 0x20
        case fLog2 = 0x30
    }

    private static let recordingModeTag: UInt16 = 0x3803
    private static let maximumMetadataSize: UInt64 = 128 * 1024 * 1024

    static func recordingMode(of url: URL) throws -> RecordingMode? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let moov = try readMoov(from: handle) else { return nil }
        return recordingMode(in: moov)
    }

    // MARK: - Atoms

    private static func readMoov(from handle: FileHandle) throws -> [UInt8]? {
        let fileSize = try handle.seekToEnd()
        var offset: UInt64 = 0

        while offset + 8 <= fileSize {
            try handle.seek(toOffset: offset)
            guard let headerData = try handle.read(upToCount: 16), headerData.count >= 8 else { return nil }
            let header = [UInt8](headerData)

            var headerSize: UInt64 = 8
            var atomSize = bigEndian(header[0..<4])
            if atomSize == 1 {
                // Size does not fit in 32 bits; the real one follows the type.
                guard header.count >= 16 else { return nil }
                atomSize = bigEndian(header[8..<16])
                headerSize = 16
            } else if atomSize == 0 {
                atomSize = fileSize - offset
            }
            guard atomSize >= headerSize, atomSize <= fileSize - offset else { return nil }

            if header[4..<8].elementsEqual("moov".utf8) {
                let contentSize = atomSize - headerSize
                guard contentSize <= maximumMetadataSize else { return nil }
                try handle.seek(toOffset: offset + headerSize)
                guard let content = try handle.read(upToCount: Int(contentSize)),
                      content.count == Int(contentSize) else { return nil }
                return [UInt8](content)
            }
            offset += atomSize
        }
        return nil
    }

    // MARK: - Maker notes

    static func recordingMode(in bytes: [UInt8]) -> RecordingMode? {
        let signature = Array("FUJIFILM".utf8)
        guard bytes.count > signature.count else { return nil }

        var index = 0
        let lastStart = bytes.count - signature.count
        while index <= lastStart {
            // The camera make is also "FUJIFILM", so a match may be a plain
            // string. In that case the tag is not found and we keep looking.
            if bytes[index] == signature[0],
               bytes[index..<(index + signature.count)].elementsEqual(signature),
               let value = tagValue(recordingModeTag, makerNotesAt: index, in: bytes) {
                return RecordingMode(rawValue: value)
            }
            index += 1
        }
        return nil
    }

    /// Maker notes: "FUJIFILM", 4 bytes offset to the directory, and then a
    /// directory of 12-byte entries (tag, type, count, value), little-endian.
    private static func tagValue(_ tag: UInt16, makerNotesAt start: Int, in bytes: [UInt8]) -> UInt32? {
        guard let directoryOffset = littleEndian32(bytes, start + 8), directoryOffset < 4096 else { return nil }
        let directory = start + Int(directoryOffset)
        guard let entryCount = littleEndian16(bytes, directory) else { return nil }

        for entryIndex in 0..<Int(entryCount) {
            let entry = directory + 2 + entryIndex * 12
            guard let entryTag = littleEndian16(bytes, entry),
                  let type = littleEndian16(bytes, entry + 2),
                  let count = littleEndian32(bytes, entry + 4) else { return nil }
            if entryTag == tag, type == 4, count == 1 {
                return littleEndian32(bytes, entry + 8)
            }
        }
        return nil
    }

    // MARK: - Bytes

    private static func bigEndian(_ bytes: ArraySlice<UInt8>) -> UInt64 {
        bytes.reduce(0) { $0 << 8 | UInt64($1) }
    }

    private static func littleEndian16(_ bytes: [UInt8], _ offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= bytes.count else { return nil }
        return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    private static func littleEndian32(_ bytes: [UInt8], _ offset: Int) -> UInt32? {
        guard let low = littleEndian16(bytes, offset), let high = littleEndian16(bytes, offset + 2) else { return nil }
        return UInt32(low) | UInt32(high) << 16
    }
}
