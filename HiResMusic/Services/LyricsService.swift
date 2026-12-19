import Foundation

final class LyricsService {
    static let shared = LyricsService()

    private let session: URLSession
    private var cache: [String: LyricsResult] = [:]

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = [
            "User-Agent": "HiResMusic-iOS/1.0"
        ]
        self.session = URLSession(configuration: config)
    }

    private struct LrcLibResponse: Decodable {
        let id: Int?
        let trackName: String?
        let artistName: String?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    func fetchLyrics(for track: Track, localDirectory: URL) async -> LyricsResult {
        if let cached = cache[track.id] {
            return cached
        }

        // 1. Check attached local .lrc file first
        if let localLrc = track.localLyricsFileName {
            let url = localDirectory.appendingPathComponent(localLrc)
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                let parsed = parseLRC(text)
                let result = LyricsResult(
                    syncedLines: parsed,
                    plainLyrics: parsed.isEmpty ? text : nil,
                    sourceLabel: "Tệp LRC cục bộ"
                )
                cache[track.id] = result
                return result
            }
        }

        // 2. Check sidecar .lrc next to local media file
        if let localMedia = track.localFileName {
            let baseName = (localMedia as NSString).deletingPathExtension
            let sidecarURL = localDirectory.appendingPathComponent("\(baseName).lrc")
            if let text = try? String(contentsOf: sidecarURL, encoding: .utf8) {
                let parsed = parseLRC(text)
                let result = LyricsResult(
                    syncedLines: parsed,
                    plainLyrics: parsed.isEmpty ? text : nil,
                    sourceLabel: "Tệp LRC cục bộ"
                )
                cache[track.id] = result
                return result
            }
        }

        // Live radio stations don't have static lyrics
        if track.isLiveStream {
            return LyricsResult(syncedLines: [], plainLyrics: nil, sourceLabel: "")
        }

        // 3. Query LRCLIB exact match (omit duration filter for 30s previews so full lyrics match accurately)
        let cleanTitle = sanitizeTitle(track.title)
        let cleanArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let lookupDuration = (track.source == .itunes && track.duration <= 35) ? 0 : track.duration

        if let exact = await queryLrcLibExact(title: cleanTitle, artist: cleanArtist, duration: lookupDuration), !exact.isEmpty {
            cache[track.id] = exact
            return exact
        }

        // 4. Fallback to LRCLIB search
        if let searched = await queryLrcLibSearch(query: "\(cleanTitle) \(cleanArtist)"), !searched.isEmpty {
            cache[track.id] = searched
            return searched
        }

        // 5. Fallback to title-only search
        if let titleOnly = await queryLrcLibSearch(query: cleanTitle), !titleOnly.isEmpty {
            cache[track.id] = titleOnly
            return titleOnly
        }

        // 6. Vietnamese diacritic-stripped fallback (e.g. "Buông Đôi Tay Nhau Ra" -> "Buong Doi Tay Nhau Ra")
        let foldedTitle = removeDiacritics(cleanTitle)
        if foldedTitle.lowercased() != cleanTitle.lowercased() {
            if let foldedRes = await queryLrcLibSearch(query: foldedTitle), !foldedRes.isEmpty {
                cache[track.id] = foldedRes
                return foldedRes
            }
        }

        return LyricsResult(syncedLines: [], plainLyrics: nil, sourceLabel: "")
    }

    private func removeDiacritics(_ text: String) -> String {
        text
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "vi_VN"))
    }

    func saveCustomLyrics(_ rawText: String, for track: Track, localDirectory: URL) -> LyricsResult {
        let parsed = parseLRC(rawText)
        let result = LyricsResult(
            syncedLines: parsed,
            plainLyrics: parsed.isEmpty ? rawText : nil,
            sourceLabel: "Lời nhạc tự nhập"
        )
        cache[track.id] = result

        let safeId = track.id.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "_", options: .regularExpression)
        let fileURL = localDirectory.appendingPathComponent("\(safeId).lrc")
        try? rawText.write(to: fileURL, atomically: true, encoding: .utf8)
        return result
    }

    private func queryLrcLibExact(title: String, artist: String, duration: Double) async -> LyricsResult? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if duration > 5 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration))))
        }
        components?.queryItems = items
        guard let url = components?.url else { return nil }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let dto = try JSONDecoder().decode(LrcLibResponse.self, from: data)
            return buildResult(from: dto)
        } catch {
            return nil
        }
    }

    private func queryLrcLibSearch(query: String) async -> LyricsResult? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query)
        ]
        guard let url = components?.url else { return nil }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let list = try JSONDecoder().decode([LrcLibResponse].self, from: data)
            // Prefer an entry with syncedLyrics
            if let synced = list.first(where: { !($0.syncedLyrics ?? "").isEmpty }) {
                return buildResult(from: synced)
            }
            if let plain = list.first(where: { !($0.plainLyrics ?? "").isEmpty }) {
                return buildResult(from: plain)
            }
            return nil
        } catch {
            return nil
        }
    }

    private func buildResult(from dto: LrcLibResponse) -> LyricsResult {
        let synced = dto.syncedLyrics.map { parseLRC($0) } ?? []
        return LyricsResult(
            syncedLines: synced,
            plainLyrics: dto.plainLyrics,
            sourceLabel: "LRCLIB"
        )
    }

    private func sanitizeTitle(_ title: String) -> String {
        // Remove common suffixes like "(Official Audio)", "[FLAC]", etc.
        let pattern = "\\s*[\\(\\[].*?(official|audio|video|lyric|flac|remaster|hd|hq).*?[\\)\\]]"
        let cleaned = title.replacingOccurrences(
            of: pattern,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Parses standard LRC format: [mm:ss.xx] or [mm:ss.xxx] with support for multiple timestamps per line.
    func parseLRC(_ content: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        let regexPattern = "\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?\\]"
        guard let regex = try? NSRegularExpression(pattern: regexPattern) else { return [] }

        for rawLine in content.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = regex.matches(in: rawLine, range: fullRange)
            guard !matches.isEmpty else { continue }

            let lastMatchEnd = matches.last!.range.location + matches.last!.range.length
            let text = nsLine.substring(from: lastMatchEnd).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for match in matches {
                let minStr = nsLine.substring(with: match.range(at: 1))
                let secStr = nsLine.substring(with: match.range(at: 2))
                let fracRange = match.range(at: 3)

                let minutes = Double(minStr) ?? 0
                let seconds = Double(secStr) ?? 0
                var fraction: Double = 0
                if fracRange.location != NSNotFound {
                    let fracStr = nsLine.substring(with: fracRange)
                    if fracStr.count == 2 {
                        fraction = (Double(fracStr) ?? 0) / 100.0
                    } else if fracStr.count == 3 {
                        fraction = (Double(fracStr) ?? 0) / 1000.0
                    } else if fracStr.count == 1 {
                        fraction = (Double(fracStr) ?? 0) / 10.0
                    }
                }
                let timestamp = minutes * 60.0 + seconds + fraction
                lines.append(LyricLine(time: timestamp, text: text))
            }
        }

        return lines.sorted { $0.time < $1.time }
    }
}
