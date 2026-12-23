import Foundation
import ImageIO

/// Makes a copy of a scan with the right date, caption and keywords.
///
/// `CGImageDestinationCopyImageSource` changes only the metadata, so the
/// image itself is not compressed again. The original is never modified.
nonisolated enum ScanWriter {
    enum WriteError: LocalizedError {
        case unreadable
        case writeFailed(String)
        case dateMissing

        var errorDescription: String? {
            switch self {
            case .unreadable: "Kunne ikke lese bildet."
            case .writeFailed(let reason): "Kunne ikke skrive bildet: \(reason)"
            case .dateMissing: "Datoen ble ikke skrevet riktig."
            }
        }
    }

    /// EXIF dates look like "2026:12:23 12:00:00".
    static func exifString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.string(from: date)
    }

    static func write(_ source: URL, to target: URL, date: Date, caption: String, keywords: [String]) throws {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil),
              let type = CGImageSourceGetType(image) else { throw WriteError.unreadable }
        guard let output = CGImageDestinationCreateWithURL(target as CFURL, type, 1, nil) else {
            throw WriteError.writeFailed(target.lastPathComponent)
        }

        let dateText = exifString(date) as CFString
        let metadata = CGImageMetadataCreateMutable()
        let values: [(CFString, CFString, CFTypeRef)] = [
            (kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal, dateText),
            (kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeDigitized, dateText),
            (kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFDateTime, dateText),
            (kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCCaptionAbstract, caption as CFString),
            (kCGImagePropertyIPTCDictionary, kCGImagePropertyIPTCKeywords, keywords as CFArray),
        ]
        for (dictionary, property, value) in values {
            CGImageMetadataSetValueMatchingImageProperty(metadata, dictionary, property, value)
        }

        let options: [CFString: Any] = [
            kCGImageDestinationMetadata: metadata,
            kCGImageDestinationMergeMetadata: true,
        ]
        var error: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(output, image, options as CFDictionary, &error) else {
            throw WriteError.writeFailed(error?.takeRetainedValue().localizedDescription ?? "ukjent feil")
        }
        guard dateTaken(target) == exifString(date) else { throw WriteError.dateMissing }
    }

    static func properties(_ url: URL) -> [CFString: Any]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    }

    static func dateTaken(_ url: URL) -> String? {
        let exif = properties(url)?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        return exif?[kCGImagePropertyExifDateTimeOriginal] as? String
    }
}
