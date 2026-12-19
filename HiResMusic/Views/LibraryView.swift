import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioPlayerManager

    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Bộ sưu tập")) {
                    NavigationLink(destination: TrackListDetailView(title: "Bài hát yêu thích", tracks: library.favorites)) {
                        HStack {
                            Image(systemName: "heart.fill")
                                .foregroundColor(.pink)
                                .frame(width: 28)
                            Text("Bài hát yêu thích")
                            Spacer()
                            Text("\(library.favorites.count)")
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink(destination: TrackListDetailView(title: "Nhạc đã tải Offline", tracks: library.downloadedTracks)) {
                        HStack {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundColor(.green)
                                .frame(width: 28)
                            Text("Nhạc & Video Offline")
                            Spacer()
                            Text("\(library.downloadedTracks.count)")
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink(destination: TrackListDetailView(title: "Nghe gần đây", tracks: library.recentlyPlayed)) {
                        HStack {
                            Image(systemName: "clock.fill")
                                .foregroundColor(.orange)
                                .frame(width: 28)
                            Text("Nghe gần đây")
                            Spacer()
                            Text("\(library.recentlyPlayed.count)")
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section(header: HStack {
                    Text("Playlist của bạn")
                    Spacer()
                    Button {
                        newPlaylistName = ""
                        showCreatePlaylist = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.pink)
                    }
                }) {
                    if library.playlists.isEmpty {
                        Text("Chưa có playlist nào. Nhấn + để tạo mới.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(library.playlists) { playlist in
                            NavigationLink(destination: PlaylistDetailView(playlistId: playlist.id)) {
                                HStack {
                                    Image(systemName: "music.note.list")
                                        .foregroundColor(.purple)
                                        .frame(width: 28)
                                    VStack(alignment: .leading) {
                                        Text(playlist.name)
                                            .font(.system(size: 15, weight: .semibold))
                                        Text("\(playlist.tracks.count) bài hát")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                library.deletePlaylist(library.playlists[idx])
                            }
                        }
                    }
                }

                Section {
                    Spacer().frame(height: 60)
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Thư viện")
            .sheet(isPresented: $showCreatePlaylist) {
                NavigationView {
                    Form {
                        Section(header: Text("Tên Playlist")) {
                            TextField("Ví dụ: Chill cuối tuần, FLAC Lossless...", text: $newPlaylistName)
                        }
                    }
                    .navigationTitle("Tạo Playlist mới")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Hủy") { showCreatePlaylist = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Tạo") {
                                library.createPlaylist(name: newPlaylistName)
                                showCreatePlaylist = false
                            }
                            .disabled(newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

struct TrackListDetailView: View {
    let title: String
    let tracks: [Track]
    @EnvironmentObject var player: AudioPlayerManager

    var body: some View {
        List {
            if tracks.isEmpty {
                Text("Danh sách đang trống.")
                    .foregroundColor(.secondary)
            } else {
                Section {
                    Button {
                        if let first = tracks.first {
                            player.play(track: first, in: tracks)
                        }
                    } label: {
                        Label("Phát tất cả (\(tracks.count) bài)", systemImage: "play.fill")
                            .foregroundColor(.pink)
                    }
                }

                Section {
                    ForEach(tracks) { track in
                        TrackRowView(track: track) {
                            player.play(track: track, in: tracks)
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PlaylistDetailView: View {
    let playlistId: UUID
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioPlayerManager

    private var playlist: Playlist? {
        library.playlists.first(where: { $0.id == playlistId })
    }

    var body: some View {
        List {
            if let pl = playlist {
                if pl.tracks.isEmpty {
                    Text("Playlist chưa có bài hát nào. Hãy mở menu (...) ở bất kỳ bài hát nào để thêm vào đây.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } else {
                    Section {
                        Button {
                            if let first = pl.tracks.first {
                                player.play(track: first, in: pl.tracks)
                            }
                        } label: {
                            Label("Phát toàn bộ Playlist", systemImage: "play.fill")
                                .foregroundColor(.pink)
                        }
                    }

                    Section {
                        ForEach(pl.tracks) { track in
                            TrackRowView(track: track) {
                                player.play(track: track, in: pl.tracks)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                library.removeTrack(pl.tracks[idx], from: pl.id)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
    }
}
