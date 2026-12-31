import Foundation

/// Where a file ends up.
nonisolated enum Destination: String, Sendable {
    case photos
    case storage

    var title: String {
        switch self {
        case .photos: "Bilder-appen"
        case .storage: "Lagringsmappen"
        }
    }
}

/// What a file on the camera card is.
nonisolated enum MediaKind: String, CaseIterable, Identifiable, Sendable {
    case photo
    case raw
    case video
    case logVideo
    case unknownVideo

    var id: String { rawValue }

    /// Photos gets what is ready to look at. RAW and video that needs grading
    /// go to storage, and so does unrecognised video, to be on the safe side.
    var defaultDestination: Destination {
        switch self {
        case .photo, .video: .photos
        case .raw, .logVideo, .unknownVideo: .storage
        }
    }

    var title: String {
        switch self {
        case .photo: "Foto"
        case .raw: "RAW"
        case .video: "Vanlig video"
        case .logVideo: "Video til grading"
        case .unknownVideo: "Usikker video"
        }
    }

    /// Used both in the list and in the light around the screen.
    var color: RGB {
        switch self {
        case .photo: RGB(255, 160, 50)
        case .raw: RGB(146, 92, 255)
        case .video: RGB(64, 150, 255)
        case .logVideo: RGB(255, 78, 140)
        case .unknownVideo: RGB(150, 160, 170)
        }
    }

    var symbol: String {
        switch self {
        case .photo: "photo"
        case .raw: "camera.aperture"
        case .video: "video"
        case .logVideo: "camera.filters"
        case .unknownVideo: "questionmark.video"
        }
    }

    /// Subfolder used inside the storage folder. Same layout as the
    /// `card_import.py` script, so both can fill the same disk.
    var storageSubfolder: String {
        switch self {
        case .photo: "JPG"
        case .raw: "RAF"
        case .video, .logVideo, .unknownVideo: "ColorLab/Footage"
        }
    }

    /// Returns nil for files the app leaves alone.
    static func classify(_ url: URL) -> MediaKind? {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg", "hif", "heif", "heic":
            return .photo
        case "raf":
            return .raw
        case "mov", "mp4":
            switch try? FujiVideoMetadata.recordingMode(of: url) {
            case .normal: return .video
            case .fLog, .fLog2, .hlg: return .logVideo
            case nil: return .unknownVideo
            }
        default:
            return nil
        }
    }
}
