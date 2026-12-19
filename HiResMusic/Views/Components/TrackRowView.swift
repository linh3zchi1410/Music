import SwiftUI

struct TrackRowView: View {
    let track: Track
    let onPlay: () -> Void

    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloader: DownloadManager

    @State private var showQualityPicker = false
    @State private var showPlaylistPicker = false

    private var isCurrent: Bool {
        player.currentTrack?.id == track.id
    }

    private var isDownloaded: Bool {
        library.isDownloaded(track)
    }

    private var activeDownload: ActiveDownload? {
        downloader.activeDownloads[track.id]
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                ArtworkView(
                    url: track.artworkURL,
                    size: 52,
                    cornerRadius: 8,
                    fallbackIcon: track.mediaKind == .video ? "film.fill" : "music.note"
                )
                if isCurrent {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 52, height: 52)
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                        .foregroundColor(.pink)
                        .font(.system(size: 18, weight: .bold))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(isCurrent ? .pink : .primary)
                    .lineLimit(1)

                Text(track.artist)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(track.qualityLabel)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(qualityBadgeColor.opacity(0.18))
                        .foregroundColor(qualityBadgeColor)
                        .cornerRadius(4)

                    if isDownloaded {
                        Label("Offline", systemImage: "arrow.down.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.green)
                    } else if track.isLiveStream {
                        Text("LIVE")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.red)
                    } else if track.duration > 0 {
                        Text(track.formattedDuration)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer(minLength: 4)

            if let dl = activeDownload, dl.status == .downloading {
                HStack(spacing: 6) {
                    ProgressView(value: dl.progress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .pink))
                        .frame(width: 44)
                    Button {
                        downloader.cancelDownload(trackId: track.id)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(BorderlessButtonStyle())
                }
            } else if !isDownloaded && track.isDownloadable && !track.downloadOptions.isEmpty {
                Button {
                    triggerDownload()
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(BorderlessButtonStyle())
            }

            Menu {
                Button {
                    onPlay()
                } label: {
                    Label("Phát ngay", systemImage: "play.fill")
                }

                if track.mediaKind == .audio {
                    Button {
                        player.enqueueNext(track)
                    } label: {
                        Label("Phát tiếp theo", systemImage: "text.insert")
                    }

                    Button {
                        player.appendToQueue(track)
                    } label: {
                        Label("Thêm vào hàng đợi", systemImage: "text.append")
                    }
                }

                Button {
                    library.toggleFavorite(track)
                } label: {
                    Label(
                        library.isFavorite(track) ? "Bỏ yêu thích" : "Thêm vào Yêu thích",
                        systemImage: library.isFavorite(track) ? "heart.slash" : "heart"
                    )
                }

                Button {
                    showPlaylistPicker = true
                } label: {
                    Label("Thêm vào Playlist", systemImage: "music.note.list")
                }

                if !isDownloaded && track.isDownloadable && !track.downloadOptions.isEmpty {
                    Button {
                        triggerDownload()
                    } label: {
                        Label("Tải xuống Offline", systemImage: "arrow.down.circle")
                    }
                } else if isDownloaded {
                    Button(role: .destructive) {
                        library.removeDownloadedTrack(track)
                    } label: {
                        Label("Xóa bản tải Offline", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .padding(8)
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onPlay()
        }
        .confirmationDialog("Chọn chất lượng tải xuống", isPresented: $showQualityPicker, titleVisibility: .visible) {
            ForEach(track.downloadOptions) { option in
                Button(optionButtonLabel(option)) {
                    downloader.startDownload(track: track, quality: option)
                }
            }
            Button("Hủy", role: .cancel) {}
        }
        .sheet(isPresented: $showPlaylistPicker) {
            AddToPlaylistSheet(track: track)
        }
    }

    private var qualityBadgeColor: Color {
        let lower = track.qualityLabel.lowercased()
        if lower.contains("flac") || lower.contains("lossless") || lower.contains("wav") || lower.contains("alac") {
            return .orange
        } else if lower.contains("preview") {
            return .cyan
        } else if lower.contains("320") || lower.contains("high") {
            return .pink
        } else if lower.contains("video") {
            return .blue
        }
        return .purple
    }

    private func triggerDownload() {
        if track.downloadOptions.count > 1 {
            showQualityPicker = true
        } else if let first = track.downloadOptions.first {
            downloader.startDownload(track: track, quality: first)
        }
    }

    private func optionButtonLabel(_ option: AudioQualityOption) -> String {
        if let size = option.formattedSize {
            return "\(option.label) (\(size))"
        }
        return option.label
    }
}

struct AddToPlaylistSheet: View {
    let track: Track
    @EnvironmentObject var library: LibraryStore
    @Environment(\.presentationMode) var presentationMode
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Tạo Playlist mới")) {
                    HStack {
                        TextField("Tên playlist...", text: $newPlaylistName)
                        Button("Tạo") {
                            let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            library.createPlaylist(name: trimmed)
                            if let created = library.playlists.first {
                                library.addTrack(track, to: created.id)
                            }
                            newPlaylistName = ""
                            presentationMode.wrappedValue.dismiss()
                        }
                        .disabled(newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section(header: Text("Playlist hiện có")) {
                    if library.playlists.isEmpty {
                        Text("Chưa có playlist nào.")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(library.playlists) { playlist in
                            Button {
                                library.addTrack(track, to: playlist.id)
                                presentationMode.wrappedValue.dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "music.note.list")
                                        .foregroundColor(.pink)
                                    VStack(alignment: .leading) {
                                        Text(playlist.name)
                                            .foregroundColor(.primary)
                                        Text("\(playlist.tracks.count) bài hát")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Thêm vào Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}
