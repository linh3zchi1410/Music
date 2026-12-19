import Foundation

enum MusicSource: String, Codable, CaseIterable, Identifiable {
    case itunes = "iTunes"
    case radioBrowser = "Radio 24/7"
    case audius = "Audius Hi-Fi"
    case internetArchive = "Internet Archive"
    case jamendo = "Jamendo CC"
    case subsonic = "Subsonic / Navidrome"
    case local = "Tệp cục bộ"
    case directURL = "URL trực tiếp"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .itunes: return "music.note"
        case .audius: return "waveform.circle.fill"
        case .internetArchive: return "opticaldisc.fill"
        case .radioBrowser: return "dot.radiowaves.left.and.right"
        case .jamendo: return "music.quarternote.3"
        case .subsonic: return "server.rack"
        case .local: return "folder.fill"
        case .directURL: return "link.circle.fill"
        }
    }
}

enum ChartRegion: String, CaseIterable, Identifiable {
    case vn = "vn"
    case kr = "kr"
    case us = "us"
    case jp = "jp"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vn: return "Việt Nam"
        case .kr: return "K-Pop"
        case .us: return "US-UK"
        case .jp: return "J-Pop"
        }
    }

    var countryCode: String {
        rawValue.uppercased()
    }
}

enum RadioGenre: String, CaseIterable, Identifiable {
    case vpop = "Nhạc Việt"
    case kpop = "K-Pop"
    case usuk = "US-UK Pop"
    case edm = "EDM"
    case lofi = "Lo-Fi Chill"

    var id: String { rawValue }
}

enum MediaKind: String, Codable, Hashable {
    case audio
    case video
}

struct AudioQualityOption: Identifiable, Codable, Hashable {
    let id: String
    let label: String
    let format: String
    let bitrateKbps: Int?
    let fileSizeBytes: Int64?
    let urlString: String

    var formattedSize: String? {
        guard let bytes = fileSizeBytes, bytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

struct Track: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var artworkURLString: String?
    var streamURLString: String
    var downloadURLString: String?
    var source: MusicSource
    var mediaKind: MediaKind
    var qualityLabel: String
    var fileExtension: String
    var isDownloadable: Bool
    var isLiveStream: Bool
    var availableQualities: [AudioQualityOption]
    var localFileName: String?
    var localLyricsFileName: String?
    var archiveIdentifier: String?

    init(
        id: String,
        title: String,
        artist: String,
        album: String = "",
        duration: Double = 0,
        artworkURLString: String? = nil,
        streamURLString: String,
        downloadURLString: String? = nil,
        source: MusicSource,
        mediaKind: MediaKind = .audio,
        qualityLabel: String = "High Quality",
        fileExtension: String = "mp3",
        isDownloadable: Bool = false,
        isLiveStream: Bool = false,
        availableQualities: [AudioQualityOption] = [],
        localFileName: String? = nil,
        localLyricsFileName: String? = nil,
        archiveIdentifier: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkURLString = artworkURLString
        self.streamURLString = streamURLString
        self.downloadURLString = downloadURLString
        self.source = source
        self.mediaKind = mediaKind
        self.qualityLabel = qualityLabel
        self.fileExtension = fileExtension
        self.isDownloadable = isDownloadable
        self.isLiveStream = isLiveStream
        self.availableQualities = availableQualities
        self.localFileName = localFileName
        self.localLyricsFileName = localLyricsFileName
        self.archiveIdentifier = archiveIdentifier
    }

    var artworkURL: URL? {
        guard let str = artworkURLString, !str.isEmpty else { return nil }
        return URL(string: str)
    }

    var formattedDuration: String {
        if isLiveStream { return "LIVE" }
        guard duration > 0, duration.isFinite else { return "--:--" }
        let totalSeconds = Int(duration)
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }

    var downloadOptions: [AudioQualityOption] {
        if !availableQualities.isEmpty {
            return availableQualities
        }
        if let dl = downloadURLString, !dl.isEmpty {
            return [
                AudioQualityOption(
                    id: "\(id)_default",
                    label: qualityLabel,
                    format: fileExtension,
                    bitrateKbps: nil,
                    fileSizeBytes: nil,
                    urlString: dl
                )
            ]
        }
        return []
    }
}

struct ArchiveCollectionItem: Identifiable, Hashable {
    let id: String
    let title: String
    let creator: String
    let artworkURLString: String
    let downloadsCount: Int
}
