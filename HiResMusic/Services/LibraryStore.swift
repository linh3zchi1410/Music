import Foundation
import SwiftUI

@MainActor
final class LibraryStore: ObservableObject {
    @Published var favorites: [Track] = []
    @Published var playlists: [Playlist] = []
    @Published var downloadedTracks: [Track] = []
    @Published var recentlyPlayed: [Track] = []
    @Published var settings: AppSettings = AppSettings()

    let offlineDirectory: URL
    let lyricsDirectory: URL
    private let metadataDirectory: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.offlineDirectory = docs.appendingPathComponent("OfflineMedia", isDirectory: true)
        self.lyricsDirectory = docs.appendingPathComponent("Lyrics", isDirectory: true)
        self.metadataDirectory = docs.appendingPathComponent("LibraryData", isDirectory: true)

        try? FileManager.default.createDirectory(at: offlineDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: lyricsDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: metadataDirectory, withIntermediateDirectories: true)

        loadAll()
    }

    // MARK: - Persistence

    private func fileURL(for name: String) -> URL {
        metadataDirectory.appendingPathComponent("\(name).json")
    }

    private func load<T: Decodable>(_ name: String, default defaultValue: T) -> T {
        let url = fileURL(for: name)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(T.self, from: data) else {
            return defaultValue
        }
        return decoded
    }

    private func save<T: Encodable>(_ value: T, as name: String) {
        let url = fileURL(for: name)
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func loadAll() {
        favorites = load("favorites", default: [])
        playlists = load("playlists", default: [])
        downloadedTracks = load("downloads", default: []).filter { track in
            guard let localName = track.localFileName else { return false }
            return FileManager.default.fileExists(atPath: offlineDirectory.appendingPathComponent(localName).path)
        }
        recentlyPlayed = load("recent", default: [])
        settings = load("settings", default: AppSettings())
    }

    func saveSettings() {
        save(settings, as: "settings")
    }

    // MARK: - Favorites

    func isFavorite(_ track: Track) -> Bool {
        favorites.contains(where: { $0.id == track.id })
    }

    func toggleFavorite(_ track: Track) {
        if let idx = favorites.firstIndex(where: { $0.id == track.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(track, at: 0)
        }
        save(favorites, as: "favorites")
    }

    // MARK: - Recently Played

    func recordPlayed(_ track: Track) {
        recentlyPlayed.removeAll(where: { $0.id == track.id })
        recentlyPlayed.insert(track, at: 0)
        if recentlyPlayed.count > 40 {
            recentlyPlayed = Array(recentlyPlayed.prefix(40))
        }
        save(recentlyPlayed, as: "recent")
    }

    // MARK: - Offline Downloads

    func isDownloaded(_ track: Track) -> Bool {
        downloadedTracks.contains(where: { $0.id == track.id })
    }

    func localFileURL(for track: Track) -> URL? {
        if let localName = track.localFileName {
            let url = offlineDirectory.appendingPathComponent(localName)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        if let saved = downloadedTracks.first(where: { $0.id == track.id }),
           let localName = saved.localFileName {
            let url = offlineDirectory.appendingPathComponent(localName)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    func addDownloadedTrack(_ track: Track) {
        downloadedTracks.removeAll(where: { $0.id == track.id })
        downloadedTracks.insert(track, at: 0)
        save(downloadedTracks, as: "downloads")
    }

    func removeDownloadedTrack(_ track: Track) {
        if let localName = track.localFileName {
            let fileURL = offlineDirectory.appendingPathComponent(localName)
            try? FileManager.default.removeItem(at: fileURL)
        }
        downloadedTracks.removeAll(where: { $0.id == track.id })
        save(downloadedTracks, as: "downloads")
    }

    func clearAllDownloads() {
        for track in downloadedTracks {
            if let localName = track.localFileName {
                let fileURL = offlineDirectory.appendingPathComponent(localName)
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
        downloadedTracks.removeAll()
        save(downloadedTracks, as: "downloads")
    }

    func totalOfflineStorageFormatted() -> String {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: offlineDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []

        var total: Int64 = 0
        for file in files {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB, .useKB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: total)
    }

    // MARK: - Playlists

    func createPlaylist(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newPlaylist = Playlist(name: trimmed)
        playlists.insert(newPlaylist, at: 0)
        save(playlists, as: "playlists")
    }

    func deletePlaylist(_ playlist: Playlist) {
        playlists.removeAll(where: { $0.id == playlist.id })
        save(playlists, as: "playlists")
    }

    func addTrack(_ track: Track, to playlistId: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if !playlists[idx].tracks.contains(where: { $0.id == track.id }) {
            playlists[idx].tracks.append(track)
            save(playlists, as: "playlists")
        }
    }

    func removeTrack(_ track: Track, from playlistId: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[idx].tracks.removeAll(where: { $0.id == track.id })
        save(playlists, as: "playlists")
    }
}
