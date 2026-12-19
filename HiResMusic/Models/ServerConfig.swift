import Foundation

enum PreferredQuality: String, Codable, CaseIterable, Identifiable {
    case lossless = "Lossless (FLAC / Gốc)"
    case high = "Cao (320 kbps)"
    case standard = "Tiêu chuẩn (192 kbps)"

    var id: String { rawValue }
}

struct SubsonicConfig: Codable, Equatable {
    var serverURL: String = ""
    var username: String = ""
    var password: String = ""
    var isEnabled: Bool = false
    var preferredBitrate: Int = 0 // 0 = Original Lossless

    var isValid: Bool {
        isEnabled &&
        !serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

struct AppSettings: Codable, Equatable {
    var preferredQuality: PreferredQuality = .lossless
    var jamendoClientId: String = ""
    var subsonic: SubsonicConfig = SubsonicConfig()
    var autoFetchLyrics: Bool = true
}
