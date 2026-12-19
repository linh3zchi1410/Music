import SwiftUI
import UIKit

struct DiscoverView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var library: LibraryStore

    @State private var selectedRegion: ChartRegion = .vn
    @State private var chartTracks: [Track] = []
    @State private var isLoadingCharts = false

    @State private var selectedRadioGenre: RadioGenre = .kpop
    @State private var radioTracks: [Track] = []
    @State private var isLoadingRadio = false

    @State private var audiusFullTracks: [Track] = []
    @State private var subsonicTracks: [Track] = []
    @State private var hasLoadedOnce = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Recently Played strip
                    if !library.recentlyPlayed.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("Nghe gần đây", subtitle: "Tiếp tục thưởng thức")
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 14) {
                                    ForEach(library.recentlyPlayed.prefix(12)) { track in
                                        VStack(alignment: .leading, spacing: 6) {
                                            ArtworkView(url: track.artworkURL, size: 112, cornerRadius: 12)
                                            Text(track.title)
                                                .font(.system(size: 13, weight: .semibold))
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(.caption)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 112)
                                        .onTapGesture {
                                            player.play(track: track, in: library.recentlyPlayed)
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }

                    // Top Charts (iTunes Public RSS — No Account Needed)
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader(
                            "Bảng xếp hạng Top Hits",
                            subtitle: "V-Pop • K-Pop • US-UK • J-Pop (không cần đăng nhập)"
                        )

                        Picker("Khu vực", selection: $selectedRegion) {
                            ForEach(ChartRegion.allCases) { region in
                                Text(region.displayName).tag(region)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .padding(.horizontal, 16)
                        .onChange(of: selectedRegion) { _ in
                            Task { await loadCharts() }
                        }

                        if isLoadingCharts && chartTracks.isEmpty {
                            ProgressView("Đang tải bảng xếp hạng \(selectedRegion.displayName)...")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                        } else if chartTracks.isEmpty {
                            Text("Không thể tải bảng xếp hạng lúc này. Kéo xuống để thử lại.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(Array(chartTracks.enumerated()), id: \.element.id) { idx, track in
                                    HStack(spacing: 10) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .foregroundColor(idx < 3 ? .pink : .secondary)
                                            .frame(width: 24, alignment: .center)

                                        TrackRowView(track: track) {
                                            player.play(track: track, in: chartTracks)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }

                    // 24/7 Music Radio by Genre
                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader(
                            "Radio Nhạc 24/7",
                            subtitle: "Phát nhạc liên tục đúng thể loại"
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(RadioGenre.allCases) { genre in
                                    Button {
                                        selectedRadioGenre = genre
                                        Task { await loadRadio() }
                                    } label: {
                                        Text(genre.rawValue)
                                            .font(.system(size: 13, weight: .semibold))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(selectedRadioGenre == genre ? Color.pink : Color(UIColor.secondarySystemBackground))
                                            .foregroundColor(selectedRadioGenre == genre ? .white : .primary)
                                            .cornerRadius(18)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        if isLoadingRadio && radioTracks.isEmpty {
                            ProgressView("Đang tải kênh Radio...")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                        } else if radioTracks.isEmpty {
                            Text("Chưa có kênh Radio khả dụng cho mục này.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 16)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(radioTracks.prefix(12)) { track in
                                    TrackRowView(track: track) {
                                        player.play(track: track, in: radioTracks)
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }

                    // Full-Length Online Tracks (Audius 320 kbps)
                    if !audiusFullTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("Nghe Full Bài • 320 kbps", subtitle: "Nhạc mở chất lượng cao trên Audius (phát trọn bài)")
                            LazyVStack(spacing: 10) {
                                ForEach(audiusFullTracks.prefix(15)) { track in
                                    TrackRowView(track: track) {
                                        player.play(track: track, in: audiusFullTracks)
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }

                    // Personal Subsonic / Navidrome Server (if configured)
                    if !subsonicTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeader("Máy chủ cá nhân (Subsonic)", subtitle: "Thư viện Lossless của riêng bạn")
                            LazyVStack(spacing: 10) {
                                ForEach(subsonicTracks) { track in
                                    TrackRowView(track: track) {
                                        player.play(track: track, in: subsonicTracks)
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }

                    Spacer().frame(height: 90)
                }
                .padding(.top, 8)
            }
            .navigationTitle("Khám phá")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await loadAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .refreshable {
                await loadAll()
            }
            .task {
                if !hasLoadedOnce {
                    hasLoadedOnce = true
                    await loadAll()
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
            Text(subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
    }

    private func loadAll() async {
        isLoadingCharts = true
        isLoadingRadio = true
        let region = selectedRegion
        let genre = selectedRadioGenre
        let subCfg = library.settings.subsonic

        async let chartsTask = fetchChartsSafe(region: region)
        async let radioTask = fetchRadioSafe(genre: genre)
        async let audiusTask = fetchAudiusSafe()
        async let subTask = fetchSubsonicSafe(config: subCfg)

        let (charts, radio, audius, sub) = await (chartsTask, radioTask, audiusTask, subTask)
        if selectedRegion == region {
            chartTracks = charts
        }
        if selectedRadioGenre == genre {
            radioTracks = radio
        }
        audiusFullTracks = audius
        subsonicTracks = sub
        isLoadingCharts = false
        isLoadingRadio = false
    }

    private func loadCharts() async {
        isLoadingCharts = true
        let region = selectedRegion
        let fetched = await fetchChartsSafe(region: region)
        if selectedRegion == region {
            chartTracks = fetched
        }
        isLoadingCharts = false
    }

    private func loadRadio() async {
        isLoadingRadio = true
        let genre = selectedRadioGenre
        let fetched = await fetchRadioSafe(genre: genre)
        if selectedRadioGenre == genre {
            radioTracks = fetched
        }
        isLoadingRadio = false
    }

    private func fetchChartsSafe(region: ChartRegion) async -> [Track] {
        (try? await MusicSourceService.shared.fetchITunesTopCharts(region: region, limit: 25)) ?? []
    }

    private func fetchRadioSafe(genre: RadioGenre) async -> [Track] {
        (try? await MusicSourceService.shared.fetchGenreRadio(genre: genre, limit: 15)) ?? []
    }

    private func fetchAudiusSafe() async -> [Track] {
        (try? await MusicSourceService.shared.fetchAudiusTrending(limit: 20)) ?? []
    }

    private func fetchSubsonicSafe(config: SubsonicConfig) async -> [Track] {
        guard config.isValid else { return [] }
        return (try? await MusicSourceService.shared.fetchSubsonicRandom(config: config, size: 20)) ?? []
    }
}
