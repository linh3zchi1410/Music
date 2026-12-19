import Foundation
import CryptoKit

// Helper to safely decode fields that Internet Archive may return as String or [String]
struct StringOrArray: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self.value = str
        } else if let arr = try? container.decode([String].self) {
            self.value = arr.joined(separator: ", ")
        } else {
            self.value = ""
        }
    }
}

final class MusicSourceService {
    static let shared = MusicSourceService()

    private let session: URLSession
    private var cachedAudiusHost: String?

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpAdditionalHeaders = [
            "User-Agent": "HiResMusic-iOS/1.0"
        ]
        self.session = URLSession(configuration: config)
    }

    // MARK: - 0. iTunes Search API & Top Charts (V-Pop, K-Pop, US-UK — No Account Needed)

    private struct ITunesSearchResponse: Decodable {
        let results: [ITunesTrackDTO]
    }

    private struct ITunesTrackDTO: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Double?
        let previewUrl: String?
        let artworkUrl100: String?
        let primaryGenreName: String?
    }

    private struct ITunesRSSEnvelope: Decodable {
        let feed: ITunesRSSFeed
    }

    private struct ITunesRSSFeed: Decodable {
        let entry: [ITunesRSSEntry]?
    }

    private struct ITunesRSSEntry: Decodable {
        let name: ITunesRSSLabel
        let artist: ITunesRSSLabel
        let images: [ITunesRSSLabel]?
        let links: [ITunesRSSLink]?
        let id: ITunesRSSId
        let category: ITunesRSSCategory?

        enum CodingKeys: String, CodingKey {
            case name = "im:name"
            case artist = "im:artist"
            case images = "im:image"
            case links = "link"
            case id
            case category
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.name = try c.decode(ITunesRSSLabel.self, forKey: .name)
            self.artist = try c.decode(ITunesRSSLabel.self, forKey: .artist)
            self.images = try? c.decode([ITunesRSSLabel].self, forKey: .images)
            self.id = try c.decode(ITunesRSSId.self, forKey: .id)
            self.category = try? c.decode(ITunesRSSCategory.self, forKey: .category)
            if let arr = try? c.decode([ITunesRSSLink].self, forKey: .links) {
                self.links = arr
            } else if let single = try? c.decode(ITunesRSSLink.self, forKey: .links) {
                self.links = [single]
            } else {
                self.links = nil
            }
        }
    }

    private struct ITunesRSSLabel: Decodable {
        let label: String
    }

    private struct ITunesRSSId: Decodable {
        let label: String
        let attributes: [String: String]?
    }

    private struct ITunesRSSCategory: Decodable {
        let attributes: [String: String]?
    }

    private struct ITunesRSSLink: Decodable {
        let attributes: [String: String]?
    }

    func searchITunes(query: String, country: String = "VN", limit: Int = 35) async throws -> [Track] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: trimmed),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: country.uppercased()),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else { return [] }

        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
        return decoded.results.compactMap { dto in
            guard let title = dto.trackName, !title.isEmpty,
                  let preview = dto.previewUrl, !preview.isEmpty else {
                return nil
            }
            let artHighRes = dto.artworkUrl100?
                .replacingOccurrences(of: "100x100bb", with: "600x600bb")
            let trackIdStr = dto.trackId.map { String($0) } ?? UUID().uuidString
            let fullDurationSec = (dto.trackTimeMillis ?? 30000) / 1000.0

            return Track(
                id: "itunes_\(trackIdStr)",
                title: title,
                artist: dto.artistName ?? "Unknown Artist",
                album: dto.collectionName ?? dto.primaryGenreName ?? "iTunes",
                duration: fullDurationSec,
                artworkURLString: artHighRes,
                streamURLString: preview,
                downloadURLString: nil,
                source: .itunes,
                mediaKind: .audio,
                qualityLabel: "AAC Preview 30s",
                fileExtension: "m4a",
                isDownloadable: false,
                isLiveStream: false,
                availableQualities: []
            )
        }
    }

    func fetchITunesTopCharts(region: ChartRegion, limit: Int = 30) async throws -> [Track] {
        guard let url = URL(string: "https://itunes.apple.com/\(region.rawValue)/rss/topsongs/limit=\(limit)/json") else {
            return []
        }
        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(ITunesRSSEnvelope.self, from: data)
        let entries = decoded.feed.entry ?? []

        return entries.compactMap { entry in
            let previewHref = entry.links?
                .first(where: {
                    $0.attributes?["rel"] == "enclosure" ||
                    ($0.attributes?["type"]?.contains("audio") ?? false)
                })?
                .attributes?["href"]
            guard let preview = previewHref, !preview.isEmpty else { return nil }

            let rawArt = entry.images?.last?.label
            let highResArt = rawArt?
                .replacingOccurrences(of: "170x170bb", with: "600x600bb")
                .replacingOccurrences(of: "60x60bb", with: "600x600bb")
            let imId = entry.id.attributes?["im:id"] ?? UUID().uuidString
            let genre = entry.category?.attributes?["label"] ?? region.displayName

            return Track(
                id: "itunes_\(imId)",
                title: entry.name.label,
                artist: entry.artist.label,
                album: "Top \(region.displayName) • \(genre)",
                duration: 30,
                artworkURLString: highResArt,
                streamURLString: preview,
                downloadURLString: nil,
                source: .itunes,
                mediaKind: .audio,
                qualityLabel: "AAC Preview 30s",
                fileExtension: "m4a",
                isDownloadable: false,
                isLiveStream: false,
                availableQualities: []
            )
        }
    }

    // MARK: - 1. Audius Public API (320 kbps Hi-Fi Streaming)

    private struct AudiusHostsResponse: Decodable {
        let data: [String]
    }

    private struct AudiusTracksResponse: Decodable {
        let data: [AudiusTrackDTO]
    }

    private struct AudiusTrackDTO: Decodable {
        let id: String
        let title: String
        let duration: Double?
        let artwork: [String: String]?
        let user: AudiusUserDTO?
        let is_downloadable: Bool?
        let downloadable: Bool?
        let genre: String?
    }

    private struct AudiusUserDTO: Decodable {
        let name: String?
        let handle: String?
    }

    private func resolveAudiusHost() async -> String {
        if let cached = cachedAudiusHost {
            return cached
        }
        guard let url = URL(string: "https://api.audius.co") else {
            return "https://discoveryprovider.audius.co"
        }
        do {
            let (data, _) = try await session.data(from: url)
            let decoded = try JSONDecoder().decode(AudiusHostsResponse.self, from: data)
            if let host = decoded.data.first(where: { $0.hasPrefix("https://") }) {
                cachedAudiusHost = host
                return host
            }
        } catch {
            // Fallback to default discovery provider
        }
        return "https://discoveryprovider.audius.co"
    }

    func fetchAudiusTrending(limit: Int = 25) async throws -> [Track] {
        let host = await resolveAudiusHost()
        guard let url = URL(string: "\(host)/v1/tracks/trending?app_name=HiResMusic&limit=\(limit)") else {
            return []
        }
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(AudiusTracksResponse.self, from: data)
        return response.data.map { mapAudiusTrack($0, host: host) }
    }

    func searchAudius(query: String, limit: Int = 25) async throws -> [Track] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let host = await resolveAudiusHost()
        var components = URLComponents(string: "\(host)/v1/tracks/search")
        components?.queryItems = [
            URLQueryItem(name: "query", value: trimmed),
            URLQueryItem(name: "app_name", value: "HiResMusic"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        guard let url = components?.url else { return [] }
        let (data, _) = try await session.data(from: url)
        let response = try JSONDecoder().decode(AudiusTracksResponse.self, from: data)
        return response.data.map { mapAudiusTrack($0, host: host) }
    }

    private func mapAudiusTrack(_ dto: AudiusTrackDTO, host: String) -> Track {
        let streamURL = "\(host)/v1/tracks/\(dto.id)/stream?app_name=HiResMusic"
        let canDownload = (dto.is_downloadable ?? false) || (dto.downloadable ?? false)
        let downloadURL = canDownload ? "\(host)/v1/tracks/\(dto.id)/download?app_name=HiResMusic" : nil
        let art = dto.artwork?["480x480"] ?? dto.artwork?["1000x1000"] ?? dto.artwork?["150x150"]
        let artistName = dto.user?.name ?? dto.user?.handle ?? "Unknown Artist"

        var qualities: [AudioQualityOption] = []
        if let dl = downloadURL {
            qualities.append(
                AudioQualityOption(
                    id: "audius_\(dto.id)_orig",
                    label: "Audius Original / 320 kbps",
                    format: "mp3",
                    bitrateKbps: 320,
                    fileSizeBytes: nil,
                    urlString: dl
                )
            )
        }

        return Track(
            id: "audius_\(dto.id)",
            title: dto.title,
            artist: artistName,
            album: dto.genre ?? "Audius",
            duration: dto.duration ?? 0,
            artworkURLString: art,
            streamURLString: streamURL,
            downloadURLString: downloadURL,
            source: .audius,
            mediaKind: .audio,
            qualityLabel: "320 kbps MP3",
            fileExtension: "mp3",
            isDownloadable: canDownload,
            isLiveStream: false,
            availableQualities: qualities
        )
    }

    // MARK: - 2. Internet Archive (Lossless FLAC & High-Quality MP3)

    private struct ArchiveSearchResponse: Decodable {
        let response: ArchiveSearchBody
    }

    private struct ArchiveSearchBody: Decodable {
        let docs: [ArchiveDoc]
    }

    private struct ArchiveDoc: Decodable {
        let identifier: String
        let title: StringOrArray?
        let creator: StringOrArray?
        let downloads: Int?
    }

    private struct ArchiveMetadataResponse: Decodable {
        let files: [ArchiveFileDTO]?
        let metadata: ArchiveItemMetadata?
    }

    private struct ArchiveItemMetadata: Decodable {
        let title: StringOrArray?
        let creator: StringOrArray?
    }

    private struct ArchiveFileDTO: Decodable {
        let name: String
        let format: String?
        let title: String?
        let length: String?
        let size: String?
        let track: String?
    }

    func fetchArchiveFeaturedCollections(limit: Int = 20) async throws -> [ArchiveCollectionItem] {
        let query = "mediatype:audio AND collection:netlabels AND (format:Flac OR format:\"VBR MP3\")"
        return try await queryArchiveCollections(rawQuery: query, limit: limit)
    }

    func searchArchiveCollections(query: String, limit: Int = 20) async throws -> [ArchiveCollectionItem] {
        let cleaned = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\"", with: "")
        guard !cleaned.isEmpty else { return [] }
        let rawQuery = "mediatype:audio AND (format:Flac OR format:\"VBR MP3\") AND (\(cleaned))"
        return try await queryArchiveCollections(rawQuery: rawQuery, limit: limit)
    }

    private func queryArchiveCollections(rawQuery: String, limit: Int) async throws -> [ArchiveCollectionItem] {
        var components = URLComponents(string: "https://archive.org/advancedsearch.php")
        components?.queryItems = [
            URLQueryItem(name: "q", value: rawQuery),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "downloads"),
            URLQueryItem(name: "sort[]", value: "downloads desc"),
            URLQueryItem(name: "rows", value: String(limit)),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "output", value: "json")
        ]
        guard let url = components?.url else { return [] }
        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(ArchiveSearchResponse.self, from: data)
        return decoded.response.docs.map { doc in
            ArchiveCollectionItem(
                id: doc.identifier,
                title: doc.title?.value.isEmpty == false ? doc.title!.value : doc.identifier,
                creator: doc.creator?.value.isEmpty == false ? doc.creator!.value : "Internet Archive",
                artworkURLString: "https://archive.org/services/img/\(doc.identifier)",
                downloadsCount: doc.downloads ?? 0
            )
        }
    }

    func fetchArchiveItemTracks(item: ArchiveCollectionItem) async throws -> [Track] {
        guard let url = URL(string: "https://archive.org/metadata/\(item.id)") else {
            return []
        }
        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(ArchiveMetadataResponse.self, from: data)
        let files = decoded.files ?? []

        let supportedExtensions: Set<String> = ["flac", "mp3", "m4a", "ogg", "wav"]
        let audioFiles = files.filter { file in
            let ext = (file.name as NSString).pathExtension.lowercased()
            return supportedExtensions.contains(ext) && !file.name.contains("_64kb")
        }

        // Group files by base name (without extension) so FLAC + MP3 + OGG become quality options for the same track
        var grouped: [String: [ArchiveFileDTO]] = [:]
        var orderedKeys: [String] = []

        for file in audioFiles {
            let nsName = file.name as NSString
            let base = nsName.deletingPathExtension
            if grouped[base] == nil {
                orderedKeys.append(base)
                grouped[base] = []
            }
            grouped[base]?.append(file)
        }

        let albumTitle = decoded.metadata?.title?.value.isEmpty == false ? decoded.metadata!.title!.value : item.title
        let artistName = decoded.metadata?.creator?.value.isEmpty == false ? decoded.metadata!.creator!.value : item.creator

        var tracks: [Track] = []
        for base in orderedKeys {
            guard let variants = grouped[base], !variants.isEmpty else { continue }

            let sortedOptions: [AudioQualityOption] = variants.compactMap { file in
                let ext = (file.name as NSString).pathExtension.lowercased()
                guard let encodedName = file.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
                    return nil
                }
                let fileURL = "https://archive.org/download/\(item.id)/\(encodedName)"
                let sizeBytes = file.size.flatMap { Int64($0) }
                let (label, bitrate) = archiveQualityMeta(ext: ext, format: file.format)
                return AudioQualityOption(
                    id: "ia_\(item.id)_\(file.name)",
                    label: label,
                    format: ext,
                    bitrateKbps: bitrate,
                    fileSizeBytes: sizeBytes,
                    urlString: fileURL
                )
            }.sorted { lhs, rhs in
                qualityRank(lhs.format) < qualityRank(rhs.format)
            }

            guard let best = sortedOptions.first else { continue }
            let primaryFile = variants.first(where: { $0.title != nil }) ?? variants[0]
            let cleanFileName = ((base as NSString).lastPathComponent)
                .replacingOccurrences(of: "_", with: " ")
            let trackTitle = (primaryFile.title?.isEmpty == false) ? primaryFile.title! : cleanFileName
            let durationSec = parseArchiveLength(primaryFile.length)

            tracks.append(
                Track(
                    id: "ia_\(item.id)_\(base)",
                    title: trackTitle,
                    artist: artistName,
                    album: albumTitle,
                    duration: durationSec,
                    artworkURLString: item.artworkURLString,
                    streamURLString: best.urlString,
                    downloadURLString: best.urlString,
                    source: .internetArchive,
                    mediaKind: .audio,
                    qualityLabel: best.label,
                    fileExtension: best.format,
                    isDownloadable: true,
                    isLiveStream: false,
                    availableQualities: sortedOptions,
                    archiveIdentifier: item.id
                )
            )
        }

        return tracks
    }

    private func archiveQualityMeta(ext: String, format: String?) -> (String, Int?) {
        switch ext {
        case "flac": return ("FLAC Lossless", 1000)
        case "wav": return ("WAV Lossless", 1411)
        case "m4a": return ("AAC / ALAC", 256)
        case "mp3":
            if let f = format, f.lowercased().contains("vbr") {
                return ("MP3 VBR (High)", 256)
            }
            return ("MP3 High", 320)
        case "ogg": return ("OGG Vorbis", 192)
        default: return (ext.uppercased(), nil)
        }
    }

    private func qualityRank(_ ext: String) -> Int {
        switch ext.lowercased() {
        case "flac": return 0
        case "wav": return 1
        case "m4a": return 2
        case "mp3": return 3
        case "ogg": return 4
        default: return 5
        }
    }

    private func parseArchiveLength(_ raw: String?) -> Double {
        guard let raw = raw, !raw.isEmpty else { return 0 }
        if let seconds = Double(raw) {
            return seconds
        }
        let parts = raw.split(separator: ":").compactMap { Double($0) }
        if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        } else if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        }
        return 0
    }

    // MARK: - 3. Radio Browser (High-Bitrate & FLAC Live Radio)

    private struct RadioStationDTO: Decodable {
        let stationuuid: String
        let name: String
        let url_resolved: String?
        let url: String?
        let favicon: String?
        let codec: String?
        let bitrate: Int?
        let country: String?
        let tags: String?
    }

    func fetchTopHiResRadio(limit: Int = 25) async throws -> [Track] {
        return try await queryRadioBrowser(query: nil, tag: "pop", countryCode: nil, minBitrate: 192, limit: limit)
    }

    func fetchGenreRadio(genre: RadioGenre, limit: Int = 25) async throws -> [Track] {
        switch genre {
        case .vpop:
            return try await queryRadioBrowser(query: nil, tag: nil, countryCode: "VN", minBitrate: 64, limit: limit)
        case .kpop:
            return try await queryRadioBrowser(query: nil, tag: "kpop", countryCode: nil, minBitrate: 96, limit: limit)
        case .usuk:
            return try await queryRadioBrowser(query: nil, tag: "pop", countryCode: nil, minBitrate: 192, limit: limit)
        case .edm:
            return try await queryRadioBrowser(query: nil, tag: "edm", countryCode: nil, minBitrate: 192, limit: limit)
        case .lofi:
            return try await queryRadioBrowser(query: nil, tag: "lofi", countryCode: nil, minBitrate: 96, limit: limit)
        }
    }

    func searchRadio(query: String, limit: Int = 25) async throws -> [Track] {
        return try await queryRadioBrowser(query: query, tag: nil, countryCode: nil, minBitrate: 96, limit: limit)
    }

    private func queryRadioBrowser(
        query: String?,
        tag: String?,
        countryCode: String?,
        minBitrate: Int,
        limit: Int
    ) async throws -> [Track] {
        let hosts = [
            "https://de1.api.radio-browser.info",
            "https://at1.api.radio-browser.info",
            "https://nl1.api.radio-browser.info"
        ]

        let excludedKeywords = [
            "buddha", "buddhist", "phat", "phật", "kinh", "thuyet phap", "thuyết pháp",
            "religion", "religious", "christian", "gospel", "quran", "islam", "bible",
            "catholic", "church", "news", "talk", "politics", "sports", "vov1", "vov2"
        ]

        var lastError: Error?
        for host in hosts {
            var components = URLComponents(string: "\(host)/json/stations/search")
            var items = [
                URLQueryItem(name: "limit", value: String(limit + 15)),
                URLQueryItem(name: "order", value: "clickcount"),
                URLQueryItem(name: "reverse", value: "true"),
                URLQueryItem(name: "hidebroken", value: "true"),
                URLQueryItem(name: "bitrateMin", value: String(minBitrate))
            ]
            if let q = query?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
                items.append(URLQueryItem(name: "name", value: q))
            }
            if let t = tag, !t.isEmpty {
                items.append(URLQueryItem(name: "tag", value: t))
            }
            if let cc = countryCode, !cc.isEmpty {
                items.append(URLQueryItem(name: "countrycode", value: cc))
            }
            components?.queryItems = items
            guard let url = components?.url else { continue }

            do {
                let (data, _) = try await session.data(from: url)
                let stations = try JSONDecoder().decode([RadioStationDTO].self, from: data)
                let filtered: [Track] = stations.compactMap { station in
                    let stream = station.url_resolved ?? station.url ?? ""
                    guard !stream.isEmpty else { return nil }
                    let rawName = station.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let combined = "\(rawName) \(station.tags ?? "")".lowercased()
                    if excludedKeywords.contains(where: { combined.contains($0) }) {
                        return nil
                    }
                    let codec = (station.codec ?? "STREAM").uppercased()
                    let br = station.bitrate ?? 0
                    let quality = br > 0 ? "LIVE \(codec) \(br) kbps" : "LIVE \(codec)"
                    let country = station.country?.isEmpty == false ? station.country! : "Global Radio"
                    return Track(
                        id: "radio_\(station.stationuuid)",
                        title: rawName,
                        artist: country,
                        album: station.tags ?? "Music Radio",
                        duration: 0,
                        artworkURLString: (station.favicon?.isEmpty == false) ? station.favicon : nil,
                        streamURLString: stream,
                        downloadURLString: nil,
                        source: .radioBrowser,
                        mediaKind: .audio,
                        qualityLabel: quality,
                        fileExtension: "mp3",
                        isDownloadable: false,
                        isLiveStream: true
                    )
                }
                return Array(filtered.prefix(limit))
            } catch {
                lastError = error
            }
        }
        if let lastError = lastError {
            throw lastError
        }
        return []
    }

    // MARK: - 4. Jamendo Public Creative Commons API (Optional Client ID)

    private struct JamendoResponse: Decodable {
        let results: [JamendoTrackDTO]
    }

    private struct JamendoTrackDTO: Decodable {
        let id: String
        let name: String
        let artist_name: String
        let album_name: String?
        let duration: Double?
        let album_image: String?
        let image: String?
        let audio: String
        let audiodownload: String?
        let audiodownload_allowed: Bool?
    }

    func fetchJamendoTracks(clientId: String, query: String? = nil, limit: Int = 25) async throws -> [Track] {
        let trimmedId = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedId.isEmpty else { return [] }

        var components = URLComponents(string: "https://api.jamendo.com/v3.0/tracks/")
        var items = [
            URLQueryItem(name: "client_id", value: trimmedId),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "audioformat", value: "mp32"),
            URLQueryItem(name: "order", value: "popularity_total")
        ]
        if let q = query?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
            items.append(URLQueryItem(name: "search", value: q))
        }
        components?.queryItems = items
        guard let url = components?.url else { return [] }

        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(JamendoResponse.self, from: data)
        return decoded.results.map { dto in
            let canDownload = (dto.audiodownload_allowed ?? false) && !(dto.audiodownload ?? "").isEmpty
            let qualities: [AudioQualityOption] = canDownload ? [
                AudioQualityOption(
                    id: "jamendo_\(dto.id)_mp3",
                    label: "MP3 High (Jamendo CC)",
                    format: "mp3",
                    bitrateKbps: 320,
                    fileSizeBytes: nil,
                    urlString: dto.audiodownload ?? dto.audio
                )
            ] : []

            return Track(
                id: "jamendo_\(dto.id)",
                title: dto.name,
                artist: dto.artist_name,
                album: dto.album_name ?? "Jamendo CC",
                duration: dto.duration ?? 0,
                artworkURLString: dto.album_image ?? dto.image,
                streamURLString: dto.audio,
                downloadURLString: canDownload ? dto.audiodownload : nil,
                source: .jamendo,
                mediaKind: .audio,
                qualityLabel: "MP3 VBR (CC)",
                fileExtension: "mp3",
                isDownloadable: canDownload,
                isLiveStream: false,
                availableQualities: qualities
            )
        }
    }

    // MARK: - 5. Subsonic / OpenSubsonic / Navidrome Personal Server

    private struct SubsonicEnvelope: Decodable {
        let subsonicResponse: SubsonicBody

        enum CodingKeys: String, CodingKey {
            case subsonicResponse = "subsonic-response"
        }
    }

    private struct SubsonicBody: Decodable {
        let status: String
        let randomSongs: SubsonicSongList?
        let searchResult3: SubsonicSearchResult3?
    }

    private struct SubsonicSongList: Decodable {
        let song: [SubsonicSongDTO]?
    }

    private struct SubsonicSearchResult3: Decodable {
        let song: [SubsonicSongDTO]?
    }

    private struct SubsonicSongDTO: Decodable {
        let id: String
        let title: String
        let artist: String?
        let album: String?
        let duration: Double?
        let coverArt: String?
        let suffix: String?
        let bitRate: Int?
        let size: Int64?
    }

    func testSubsonicConnection(config: SubsonicConfig) async -> Bool {
        guard let url = subsonicURL(endpoint: "ping", config: config, extra: []) else {
            return false
        }
        do {
            let (data, _) = try await session.data(from: url)
            let decoded = try JSONDecoder().decode(SubsonicEnvelope.self, from: data)
            return decoded.subsonicResponse.status == "ok"
        } catch {
            return false
        }
    }

    func fetchSubsonicRandom(config: SubsonicConfig, size: Int = 25) async throws -> [Track] {
        guard config.isValid,
              let url = subsonicURL(endpoint: "getRandomSongs", config: config, extra: [
                URLQueryItem(name: "size", value: String(size))
              ]) else { return [] }

        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(SubsonicEnvelope.self, from: data)
        let songs = decoded.subsonicResponse.randomSongs?.song ?? []
        return songs.map { mapSubsonicSong($0, config: config) }
    }

    func searchSubsonic(query: String, config: SubsonicConfig) async throws -> [Track] {
        guard config.isValid else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        guard let url = subsonicURL(endpoint: "search3", config: config, extra: [
            URLQueryItem(name: "query", value: trimmed),
            URLQueryItem(name: "songCount", value: "30")
        ]) else { return [] }

        let (data, _) = try await session.data(from: url)
        let decoded = try JSONDecoder().decode(SubsonicEnvelope.self, from: data)
        let songs = decoded.subsonicResponse.searchResult3?.song ?? []
        return songs.map { mapSubsonicSong($0, config: config) }
    }

    private func mapSubsonicSong(_ song: SubsonicSongDTO, config: SubsonicConfig) -> Track {
        let suffix = (song.suffix ?? "flac").lowercased()
        let originalURL = subsonicURL(endpoint: "download", config: config, extra: [
            URLQueryItem(name: "id", value: song.id)
        ])?.absoluteString ?? ""

        let stream320 = subsonicURL(endpoint: "stream", config: config, extra: [
            URLQueryItem(name: "id", value: song.id),
            URLQueryItem(name: "maxBitRate", value: "320"),
            URLQueryItem(name: "format", value: "mp3")
        ])?.absoluteString ?? originalURL

        let stream192 = subsonicURL(endpoint: "stream", config: config, extra: [
            URLQueryItem(name: "id", value: song.id),
            URLQueryItem(name: "maxBitRate", value: "192"),
            URLQueryItem(name: "format", value: "mp3")
        ])?.absoluteString ?? originalURL

        let stream128 = subsonicURL(endpoint: "stream", config: config, extra: [
            URLQueryItem(name: "id", value: song.id),
            URLQueryItem(name: "maxBitRate", value: "128"),
            URLQueryItem(name: "format", value: "mp3")
        ])?.absoluteString ?? originalURL

        let coverURL: String? = song.coverArt.flatMap { coverId in
            subsonicURL(endpoint: "getCoverArt", config: config, extra: [
                URLQueryItem(name: "id", value: coverId),
                URLQueryItem(name: "size", value: "600")
            ])?.absoluteString
        }

        let origLabel = suffix == "flac" ? "FLAC Lossless (Gốc)" : "\(suffix.uppercased()) Gốc"
        let qualities = [
            AudioQualityOption(id: "sub_\(song.id)_orig", label: origLabel, format: suffix, bitrateKbps: song.bitRate, fileSizeBytes: song.size, urlString: originalURL),
            AudioQualityOption(id: "sub_\(song.id)_320", label: "MP3 320 kbps", format: "mp3", bitrateKbps: 320, fileSizeBytes: nil, urlString: stream320),
            AudioQualityOption(id: "sub_\(song.id)_192", label: "MP3 192 kbps", format: "mp3", bitrateKbps: 192, fileSizeBytes: nil, urlString: stream192),
            AudioQualityOption(id: "sub_\(song.id)_128", label: "MP3 128 kbps", format: "mp3", bitrateKbps: 128, fileSizeBytes: nil, urlString: stream128)
        ]

        let preferredStream: String
        switch config.preferredBitrate {
        case 320: preferredStream = stream320
        case 192: preferredStream = stream192
        case 128: preferredStream = stream128
        default: preferredStream = originalURL
        }

        return Track(
            id: "subsonic_\(song.id)",
            title: song.title,
            artist: song.artist ?? "Unknown Artist",
            album: song.album ?? "Personal Server",
            duration: song.duration ?? 0,
            artworkURLString: coverURL,
            streamURLString: preferredStream,
            downloadURLString: originalURL,
            source: .subsonic,
            mediaKind: .audio,
            qualityLabel: origLabel,
            fileExtension: suffix,
            isDownloadable: true,
            isLiveStream: false,
            availableQualities: qualities
        )
    }

    private func subsonicURL(endpoint: String, config: SubsonicConfig, extra: [URLQueryItem]) -> URL? {
        var base = config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.hasSuffix("/") {
            base.removeLast()
        }
        guard !base.isEmpty else { return nil }
        let salt = String(UUID().uuidString.prefix(8)).lowercased()
        let token = md5Hex(config.password + salt)

        var components = URLComponents(string: "\(base)/rest/\(endpoint)")
        var items = [
            URLQueryItem(name: "u", value: config.username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: "1.16.1"),
            URLQueryItem(name: "c", value: "HiResMusic"),
            URLQueryItem(name: "f", value: "json")
        ]
        items.append(contentsOf: extra)
        components?.queryItems = items
        return components?.url
    }

    private func md5Hex(_ string: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02hhx", $0) }.joined()
    }
}
