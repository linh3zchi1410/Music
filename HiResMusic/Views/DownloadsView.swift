import SwiftUI
import UniformTypeIdentifiers

struct DownloadsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloader: DownloadManager
    @EnvironmentObject var player: AudioPlayerManager

    @State private var showFileImporter = false
    @State private var showDirectURLSheet = false
    @State private var directURL = ""
    @State private var directTitle = ""
    @State private var directArtist = ""

    var body: some View {
        NavigationView {
            List {
                // Quick Actions Section
                Section(header: Text("Nhập & Tải Offline")) {
                    Button {
                        showFileImporter = true
                    } label: {
                        HStack {
                            Image(systemName: "folder.badge.plus")
                                .foregroundColor(.pink)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Nhập tệp nhạc / video từ Tệp (Files)")
                                    .foregroundColor(.primary)
                                Text("Hỗ trợ FLAC, ALAC, WAV, MP3, M4A, MP4, MOV & lời .LRC")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    Button {
                        directURL = ""
                        directTitle = ""
                        directArtist = ""
                        showDirectURLSheet = true
                    } label: {
                        HStack {
                            Image(systemName: "link.badge.plus")
                                .foregroundColor(.blue)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tải từ đường dẫn tệp trực tiếp (URL)")
                                    .foregroundColor(.primary)
                                Text("Tải tệp .flac, .mp3, .wav, .mp4 từ nguồn mở hoặc máy chủ cá nhân")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    HStack {
                        Image(systemName: "internaldrive.fill")
                            .foregroundColor(.orange)
                            .frame(width: 28)
                        Text("Dung lượng Offline đã dùng")
                        Spacer()
                        Text(library.totalOfflineStorageFormatted())
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }

                // Active Downloads
                if !downloader.sortedActiveDownloads.isEmpty {
                    Section(header: Text("Đang tải xuống (\(downloader.sortedActiveDownloads.count))")) {
                        ForEach(downloader.sortedActiveDownloads) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.track.title)
                                            .font(.system(size: 15, weight: .semibold))
                                            .lineLimit(1)
                                        Text("\(item.quality.label) • \(item.formattedProgress)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        downloader.cancelDownload(trackId: item.id)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(BorderlessButtonStyle())
                                }

                                if item.status == .downloading {
                                    ProgressView(value: item.progress)
                                        .progressViewStyle(LinearProgressViewStyle(tint: .pink))
                                } else if let err = item.errorMessage {
                                    Text(err)
                                        .font(.caption)
                                        .foregroundColor(.red)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                // Completed Offline Media
                Section(header: Text("Thư viện Offline (\(library.downloadedTracks.count))")) {
                    if library.downloadedTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Chưa có tệp offline nào.")
                                .font(.subheadline)
                            Text("Tải album FLAC từ Internet Archive, kết nối máy chủ Subsonic hoặc nhập tệp cục bộ từ ứng dụng Tệp để nghe không cần mạng.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else {
                        Button {
                            let audioTracks = library.downloadedTracks.filter { $0.mediaKind == .audio }
                            if let first = audioTracks.first {
                                player.play(track: first, in: audioTracks)
                            }
                        } label: {
                            Label("Phát tất cả nhạc Offline", systemImage: "play.circle.fill")
                                .foregroundColor(.pink)
                        }

                        ForEach(library.downloadedTracks) { track in
                            TrackRowView(track: track) {
                                player.play(track: track, in: library.downloadedTracks)
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                library.removeDownloadedTrack(library.downloadedTracks[idx])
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
            .navigationTitle("Tải xuống")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio, .movie, .plainText],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        await downloader.importLocalFiles(urls: urls)
                    }
                case .failure(let error):
                    downloader.lastNotice = "Lỗi chọn tệp: \(error.localizedDescription)"
                }
            }
            .sheet(isPresented: $showDirectURLSheet) {
                NavigationView {
                    Form {
                        Section(header: Text("Đường dẫn tệp trực tiếp")) {
                            TextField("https://example.com/song.flac", text: $directURL)
                                .keyboardType(.URL)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                            TextField("Tên bài hát / video (tùy chọn)", text: $directTitle)
                            TextField("Nghệ sĩ / nguồn (tùy chọn)", text: $directArtist)
                        }

                        Section(footer: Text("Chỉ hỗ trợ tải trực tiếp từ các đường dẫn tệp âm thanh/video công khai hợp lệ (.flac, .mp3, .wav, .m4a, .mp4, .mov) hoặc máy chủ cá nhân. Không hỗ trợ tải từ các nền tảng có bảo vệ bản quyền như YouTube/Spotify.")) {
                            Button("Bắt đầu tải xuống") {
                                downloader.downloadDirectMediaURL(
                                    urlString: directURL,
                                    customTitle: directTitle,
                                    customArtist: directArtist
                                )
                                showDirectURLSheet = false
                            }
                            .disabled(directURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .navigationTitle("Tải từ URL trực tiếp")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Hủy") { showDirectURLSheet = false }
                        }
                    }
                }
            }
            .alert(
                "Thông báo",
                isPresented: Binding(
                    get: { downloader.lastNotice != nil },
                    set: { if !$0 { downloader.lastNotice = nil } }
                )
            ) {
                Button("OK", role: .cancel) {
                    downloader.lastNotice = nil
                }
            } message: {
                Text(downloader.lastNotice ?? "")
            }
        }
        .navigationViewStyle(.stack)
    }
}
