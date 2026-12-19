import Foundation

struct LyricLine: Identifiable, Equatable, Hashable {
    let id = UUID()
    let time: Double
    let text: String
}

struct LyricsResult: Equatable {
    let syncedLines: [LyricLine]
    let plainLyrics: String?
    let sourceLabel: String

    var hasSynced: Bool {
        !syncedLines.isEmpty
    }

    var isEmpty: Bool {
        syncedLines.isEmpty && (plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
}
