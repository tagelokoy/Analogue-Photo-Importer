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

    /// Unrecognised video goes to storage: nothing is lost, and Photos is not
    /// filled with flat log footage by mistake.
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
        case .logVideo: "F-Log-video"
        case .unknownVideo: "Usikker video"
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

    /// Subfolder used inside the storage folder.
    var storageFolderName: String {
        switch self {
        case .photo: "Bilder"
        case .raw: "RAW"
        case .video: "Video"
        case .logVideo: "F-Log"
        case .unknownVideo: "Usikker video"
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
            case .normal, .hlg: return .video
            case .fLog, .fLog2: return .logVideo
            case nil: return .unknownVideo
            }
        default:
            return nil
        }
    }
}
