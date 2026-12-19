import SwiftUI
import UIKit

struct FullPlayerView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloader: DownloadManager
    @Environment(\.presentationMode) var presentationMode

    @State private var selectedPanel: Int = 0 // 0 = Trình phát, 1 = Lời nhạc
    @State private var isScrubbing = false
    @State private var scrubTime: Double = 0

    @State private var showQueueSheet = false
    @State private var showPlaylistSheet = false
    @State private var showQualityPicker = false
    @State private var showSleepTimerSheet = false
    @State private var showManualLyricsSheet = false
    @State private var manualLyricsDraft = ""

    var body: some View {
        GeometryReader { geo in
            let safeWidth = geo.size.width
            let artSize = max(160, min(safeWidth - 88, geo.size.height * 0.30))

            VStack(spacing: 12) {
                // Drag indicator pill
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 40, height: 5)
                    .padding(.top, 8)

                if let track = player.currentTrack {
                    topBar(track: track)

                    // Clear top switcher between Player and Full Lyrics
                    Picker("Chế độ xem", selection: $selectedPanel) {
                        Text("Đang phát").tag(0)
                        Text("Lời nhạc").tag(1)
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .padding(.horizontal, 4)

                    if selectedPanel == 1 {
                        lyricsSection(track: track)
                    } else {
                        artworkSection(track: track, artSize: artSize)
                    }

                    trackTitleRow(track: track)
                    scrubberSection(track: track)
                    transportControls(track: track)
                    bottomUtilityBar(track: track)
                } else {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "music.note")
                            .font(.system(size: 48))
                            .foregroundColor(.white.opacity(0.6))
                        Text("Chưa có bài hát nào đang phát")
                            .foregroundColor(.white.opacity(0.8))
                        Button("Quay lại") {
                            dismissPlayer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Color.pink)
                        .foregroundColor(.white)
                        .cornerRadius(18)
                    }
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
            .frame(width: geo.size.width, height: geo.size.height)
            .background(
                backgroundLayer(size: geo.size)
                    .ignoresSafeArea()
            )
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showQueueSheet) {
            QueueSheetView()
        }
        .sheet(isPresented: $showPlaylistSheet) {
            if let track = player.currentTrack {
                AddToPlaylistSheet(track: track)
            }
        }
        .sheet(isPresented: $showManualLyricsSheet) {
            ManualLyricsEditorSheet(text: $manualLyricsDraft) { savedText in
                player.saveManualLyrics(savedText)
            }
        }
        .confirmationDialog("Hẹn giờ tắt nhạc", isPresented: $showSleepTimerSheet, titleVisibility: .visible) {
            Button("15 phút") { player.setSleepTimer(minutes: 15) }
            Button("30 phút") { player.setSleepTimer(minutes: 30) }
            Button("45 phút") { player.setSleepTimer(minutes: 45) }
            Button("60 phút") { player.setSleepTimer(minutes: 60) }
            Button("Hết bài hiện tại") { player.setSleepAfterCurrentTrack() }
            if player.sleepTimerSecondsRemaining != nil || player.sleepAfterCurrentTrack {
                Button("Tắt hẹn giờ", role: .destructive) { player.setSleepTimer(minutes: nil) }
            }
            Button("Hủy", role: .cancel) {}
        }
        .confirmationDialog("Chọn chất lượng tải xuống", isPresented: $showQualityPicker, titleVisibility: .visible) {
            if let track = player.currentTrack {
                ForEach(track.downloadOptions) { option in
                    Button(option.formattedSize != nil ? "\(option.label) (\(option.formattedSize!))" : option.label) {
                        downloader.startDownload(track: track, quality: option)
                    }
                }
            }
            Button("Hủy", role: .cancel) {}
        }
    }

    private func dismissPlayer() {
        player.isFullPlayerPresented = false
        presentationMode.wrappedValue.dismiss()
    }

    // MARK: - Constrained Background (Never overflows mobile width)

    private func backgroundLayer(size: CGSize) -> some View {
        ZStack {
            Color.black
            if let artURL = player.currentTrack?.artworkURL {
                AsyncImage(url: artURL) { phase in
                    if case .success(let img) = phase {
                        img
                            .resizable()
                            .scaledToFill()
                            .frame(width: size.width, height: size.height + 120)
                            .clipped()
                            .blur(radius: 55)
                            .opacity(0.45)
                    }
                }
            } else {
                LinearGradient(
                    colors: [Color.purple.opacity(0.5), Color.black, Color.pink.opacity(0.25)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            LinearGradient(
                colors: [Color.black.opacity(0.35), Color.black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: size.width, height: size.height + 120)
        .clipped()
        .allowsHitTesting(false)
    }

    // MARK: - Top Bar

    private func topBar(track: Track) -> some View {
        HStack {
            Button {
                dismissPlayer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .bold))
                    Text("Đóng")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.14))
                .cornerRadius(16)
            }

            Spacer()

            VStack(spacing: 2) {
                Text(track.source.rawValue.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.75))

                HStack(spacing: 4) {
                    Text(track.qualityLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(track.source == .itunes ? .cyan : .orange)
                    if player.isPlayingOfflineCopy {
                        Text("• OFFLINE")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.green)
                    }
                }
            }

            Spacer()

            Menu {
                Menu("Tốc độ phát (\(String(format: "%.2gx", player.playbackRate)))") {
                    ForEach([Float(0.5), 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                        Button {
                            player.setPlaybackRate(rate)
                        } label: {
                            HStack {
                                Text(String(format: "%.2gx", rate))
                                if player.playbackRate == rate {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Button {
                    showSleepTimerSheet = true
                } label: {
                    Label("Hẹn giờ tắt nhạc", systemImage: "moon.zzz")
                }

                Button {
                    showPlaylistSheet = true
                } label: {
                    Label("Thêm vào Playlist", systemImage: "music.note.list")
                }

                Button {
                    manualLyricsDraft = ""
                    showManualLyricsSheet = true
                } label: {
                    Label("Nhập / dán lời LRC", systemImage: "text.badge.plus")
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.white.opacity(0.9))
                    .frame(width: 36, height: 36)
            }
        }
    }

    // MARK: - Artwork + Inline Live Lyrics Preview

    private func artworkSection(track: Track, artSize: CGFloat) -> some View {
        VStack(spacing: 12) {
            Spacer(minLength: 2)

            ArtworkView(url: track.artworkURL, size: artSize, cornerRadius: 18)
                .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 10)
                .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: player.isPlaying)

            // Inline live lyrics preview card (1 tap to open full lyrics)
            inlineLyricsPreviewCard()

            if let err = player.errorMessage {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            if let rem = player.sleepTimerSecondsRemaining {
                Label("Tắt nhạc sau \(formatTime(Double(rem)))", systemImage: "moon.zzz.fill")
                    .font(.caption)
                    .foregroundColor(.yellow)
            } else if player.sleepAfterCurrentTrack {
                Label("Sẽ tắt sau khi hết bài này", systemImage: "moon.zzz.fill")
                    .font(.caption)
                    .foregroundColor(.yellow)
            }

            Spacer(minLength: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func inlineLyricsPreviewCard() -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedPanel = 1
            }
        } label: {
            VStack(spacing: 4) {
                if player.isLoadingLyrics {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.75)
                        Text("Đang tìm lời bài hát...")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.75))
                    }
                } else if let result = player.lyrics, result.hasSynced {
                    let activeIdx = player.activeLyricLineIndex() ?? 0
                    let currentText = result.syncedLines.indices.contains(activeIdx)
                        ? result.syncedLines[activeIdx].text
                        : result.syncedLines.first?.text ?? ""
                    let nextText = result.syncedLines.indices.contains(activeIdx + 1)
                        ? result.syncedLines[activeIdx + 1].text
                        : ""

                    Text(currentText)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if !nextText.isEmpty {
                        Text(nextText)
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                } else if let plain = player.lyrics?.plainLyrics, !plain.isEmpty {
                    let firstLine = plain
                        .components(separatedBy: .newlines)
                        .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? "Xem toàn bộ lời bài hát"
                    Text(firstLine)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text("Chạm để xem toàn bộ lời nhạc")
                        .font(.caption2)
                        .foregroundColor(.pink)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "quote.bubble")
                            .font(.caption)
                        Text("Chạm để xem hoặc nhập lời bài hát")
                            .font(.caption)
                    }
                    .foregroundColor(.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.10))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - Full Synced Lyrics Section

    private func lyricsSection(track: Track) -> some View {
        VStack(spacing: 8) {
            if player.isLoadingLyrics {
                Spacer()
                ProgressView("Đang tìm lời bài hát...")
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
            } else if let result = player.lyrics, result.hasSynced {
                let activeIdx = player.activeLyricLineIndex()
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            Spacer().frame(height: 12)
                            ForEach(Array(result.syncedLines.enumerated()), id: \.element.id) { idx, line in
                                let isActive = idx == activeIdx
                                Text(line.text)
                                    .font(.system(size: isActive ? 20 : 16, weight: isActive ? .bold : .medium))
                                    .foregroundColor(isActive ? .white : .white.opacity(0.45))
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(idx)
                                    .onTapGesture {
                                        player.seek(to: line.time)
                                    }
                                    .animation(.easeInOut(duration: 0.2), value: isActive)
                            }
                            Spacer().frame(height: 48)
                        }
                        .padding(.horizontal, 6)
                    }
                    .onChange(of: activeIdx) { newIdx in
                        if let target = newIdx {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                proxy.scrollTo(target, anchor: .center)
                            }
                        }
                    }
                }

                HStack {
                    Text("Nguồn: \(result.sourceLabel) • Chạm dòng lời để tua")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.55))
                    Spacer()
                    Button("Sửa LRC") {
                        manualLyricsDraft = ""
                        showManualLyricsSheet = true
                    }
                    .font(.caption2)
                    .foregroundColor(.pink)
                }
            } else if let plain = player.lyrics?.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ScrollView(showsIndicators: false) {
                    Text(plain)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .lineSpacing(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 4)
                }
            } else {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 38))
                        .foregroundColor(.white.opacity(0.5))
                    Text("Chưa tìm thấy lời bài hát tự động")
                        .font(.headline)
                        .foregroundColor(.white.opacity(0.85))
                    Text("Bạn có thể bấm thử lại hoặc tự dán lời bài hát / file LRC cho bài này.")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button {
                            player.loadLyricsForCurrentTrack(track: track)
                        } label: {
                            Label("Tìm lại", systemImage: "arrow.clockwise")
                                .font(.subheadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.18))
                                .foregroundColor(.white)
                                .cornerRadius(18)
                        }
                        Button {
                            manualLyricsDraft = ""
                            showManualLyricsSheet = true
                        } label: {
                            Label("Dán lời nhạc", systemImage: "square.and.pencil")
                                .font(.subheadline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.pink)
                                .foregroundColor(.white)
                                .cornerRadius(18)
                        }
                    }
                }
                .padding(.horizontal, 16)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Title & Favorite Row

    private func trackTitleRow(track: Track) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.75))
                    .lineLimit(1)
            }

            Spacer()

            Button {
                library.toggleFavorite(track)
            } label: {
                Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                    .font(.system(size: 22))
                    .foregroundColor(library.isFavorite(track) ? .pink : .white.opacity(0.85))
            }
        }
    }

    // MARK: - Scrubber

    private func scrubberSection(track: Track) -> some View {
        VStack(spacing: 4) {
            if track.isLiveStream {
                HStack {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                    Text("ĐANG PHÁT TRỰC TIẾP 24/7")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.85))
                    Spacer()
                }
                .padding(.vertical, 6)
            } else {
                let maxDur = max(player.duration, 1)
                Slider(
                    value: Binding(
                        get: { isScrubbing ? scrubTime : player.currentTime },
                        set: { newVal in
                            scrubTime = newVal
                        }
                    ),
                    in: 0...maxDur,
                    onEditingChanged: { editing in
                        isScrubbing = editing
                        if !editing {
                            player.seek(to: scrubTime)
                        }
                    }
                )
                .accentColor(.white)

                HStack {
                    Text(formatTime(isScrubbing ? scrubTime : player.currentTime))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text("-\(formatTime(max(0, maxDur - (isScrubbing ? scrubTime : player.currentTime))))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
    }

    // MARK: - Transport Controls

    private func transportControls(track: Track) -> some View {
        HStack(spacing: 0) {
            Button {
                player.isShuffleEnabled.toggle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(player.isShuffleEnabled ? .pink : .white.opacity(0.7))
                    .frame(maxWidth: .infinity)
            }

            Button {
                player.previousTrack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
            }

            Button {
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 62, height: 62)
                    if player.isBuffering {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .black))
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.black)
                            .offset(x: player.isPlaying ? 0 : 2)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button {
                player.nextTrack()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
            }

            Button {
                player.repeatMode.cycle()
            } label: {
                Image(systemName: player.repeatMode.iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(player.repeatMode == .off ? .white.opacity(0.7) : .pink)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: - Bottom Utility Bar

    private func bottomUtilityBar(track: Track) -> some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedPanel = (selectedPanel == 1) ? 0 : 1
                }
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: selectedPanel == 1 ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 19))
                    Text("Lời nhạc")
                        .font(.system(size: 10))
                }
                .foregroundColor(selectedPanel == 1 ? .pink : .white.opacity(0.85))
            }
            .frame(maxWidth: .infinity)

            if library.isDownloaded(track) {
                VStack(spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 19))
                    Text("Đã tải")
                        .font(.system(size: 10))
                }
                .foregroundColor(.green)
                .frame(maxWidth: .infinity)
            } else if track.isDownloadable && !track.downloadOptions.isEmpty {
                Button {
                    if track.downloadOptions.count > 1 {
                        showQualityPicker = true
                    } else if let first = track.downloadOptions.first {
                        downloader.startDownload(track: track, quality: first)
                    }
                } label: {
                    VStack(spacing: 3) {
                        if let active = downloader.activeDownloads[track.id], active.status == .downloading {
                            ProgressView()
                                .frame(height: 19)
                            Text("\(Int(active.progress * 100))%")
                                .font(.system(size: 10))
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 19))
                            Text("Tải về")
                                .font(.system(size: 10))
                        }
                    }
                    .foregroundColor(.white.opacity(0.85))
                }
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 3) {
                AirPlayButton(tintColor: .white)
                    .frame(width: 22, height: 20)
                Text("AirPlay")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.85))
            }
            .frame(maxWidth: .infinity)

            Button {
                showQueueSheet = true
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 19))
                    Text("Hàng đợi")
                        .font(.system(size: 10))
                }
                .foregroundColor(.white.opacity(0.85))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

struct QueueSheetView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        NavigationView {
            List {
                if player.queue.isEmpty {
                    Text("Hàng đợi đang trống.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(Array(player.queue.enumerated()), id: \.element.id) { idx, track in
                        HStack(spacing: 12) {
                            ArtworkView(url: track.artworkURL, size: 44, cornerRadius: 6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 15, weight: idx == player.currentIndex ? .bold : .regular))
                                    .foregroundColor(idx == player.currentIndex ? .pink : .primary)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if idx == player.currentIndex {
                                Image(systemName: "waveform")
                                    .foregroundColor(.pink)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            player.jumpToQueueIndex(idx)
                        }
                    }
                    .onDelete { offsets in
                        player.removeFromQueue(at: offsets)
                    }
                    .onMove { src, dst in
                        player.moveQueueItem(from: src, to: dst)
                    }
                }
            }
            .navigationTitle("Danh sách phát (\(player.queue.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
        }
    }
}

struct ManualLyricsEditorSheet: View {
    @Binding var text: String
    let onSave: (String) -> Void
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hỗ trợ cả lời thường và định dạng LRC đồng bộ thời gian (ví dụ: [00:15.20] Câu hát đầu tiên).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)

                TextEditor(text: $text)
                    .padding(8)
                    .background(Color(UIColor.secondarySystemBackground))
                    .cornerRadius(10)
                    .padding(.horizontal)
            }
            .padding(.top, 12)
            .navigationTitle("Nhập lời bài hát")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(text)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
