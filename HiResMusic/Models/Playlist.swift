import Foundation

struct Playlist: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var createdAt: Date
    var tracks: [Track]

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), tracks: [Track] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.tracks = tracks
    }
}
