import SwiftUI
import UIKit

enum SearchFilter: String, CaseIterable, Identifiable {
    case songs = "Bài hát (30s)"
    case audiusFull = "Full 320k (Audius)"
    case radio = "Radio 24/7"
    case offline = "Nhạc Offline"
    case subsonic = "Subsonic"

    var id: String { rawValue }
}

struct SearchView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var library: LibraryStore

    @State private var query = ""
    @State private var selectedFilter: SearchFilter = .songs
    @State private var searchRegion: ChartRegion = .vn
    @State private var isSearching = false
    @State private var trackResults: [Track] = []
    @State private var hasSearched = false

    private let quickSuggestions = [
        "Sơn Tùng M-TP",
        "HIEUTHUHAI",
        "Wren Evans",
        "BLACKPINK",
        "BTS",
        "NewJeans",
        "Taylor Swift",
        "The Weeknd"
    ]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Filter Tabs
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SearchFilter.allCases) { filter in
                            if filter == .subsonic && !library.settings.subsonic.isValid {
                                EmptyView()
                            } else {
                                Button {
                                    selectedFilter = filter
                                    if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Task { await performSearch() }
                                    }
                                } label: {
                                    Text(filter.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(selectedFilter == filter ? Color.pink : Color(UIColor.secondarySystemBackground))
                                        .foregroundColor(selectedFilter == filter ? .white : .primary)
                                        .cornerRadius(18)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }

                // Region picker for iTunes Song/Artist Search
                if selectedFilter == .songs {
                    HStack(spacing: 8) {
                        Text("Kho nhạc:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        ForEach(ChartRegion.allCases) { region in
                            Button {
                                searchRegion = region
                                if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Task { await performSearch() }
                                }
                            } label: {
                                Text(region.displayName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(searchRegion == region ? Color.pink.opacity(0.22) : Color(UIColor.tertiarySystemBackground))
                                    .foregroundColor(searchRegion == region ? .pink : .secondary)
                                    .cornerRadius(10)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                }

                if isSearching {
                    Spacer()
                    ProgressView("Đang tìm kiếm...")
                    Spacer()
                } else if !hasSearched {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(spacing: 10) {
                                Image(systemName: "magnifyingglass.circle.fill")
                                    .font(.system(size: 48))
                                    .foregroundColor(.pink.opacity(0.85))
                                Text("Tìm chuẩn bài hát & ca sĩ")
                                    .font(.headline)
                                Text("Hỗ trợ tìm kiếm chính xác V-Pop, K-Pop, US-UK, J-Pop kèm lời bài hát đồng bộ — không cần tài khoản.")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 28)

                            VStack(alignment: .leading, spacing: 10) {
                                Text("Gợi ý tìm nhanh")
                                    .font(.system(size: 15, weight: .semibold))
                                    .padding(.horizontal, 16)

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 10)], spacing: 10) {
                                    ForEach(quickSuggestions, id: \.self) { term in
                                        Button {
                                            query = term
                                            selectedFilter = .songs
                                            Task { await performSearch() }
                                        } label: {
                                            HStack {
                                                Image(systemName: "music.note")
                                                    .font(.caption)
                                                Text(term)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .padding(.horizontal, 10)
                                            .background(Color(UIColor.secondarySystemBackground))
                                            .foregroundColor(.primary)
                                            .cornerRadius(10)
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                            .padding(.top, 8)
                        }
                    }
                } else if trackResults.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Text("Không tìm thấy kết quả cho \"\(query)\".")
                            .foregroundColor(.secondary)
                        if selectedFilter == .songs && searchRegion == .vn {
                            Button("Thử tìm trên kho US-UK / Quốc tế") {
                                searchRegion = .us
                                Task { await performSearch() }
                            }
                            .font(.subheadline)
                            .foregroundColor(.pink)
                        }
                    }
                    Spacer()
                } else {
                    List {
                        Section(header: Text("Kết quả (\(trackResults.count))")) {
                            ForEach(trackResults) { track in
                                TrackRowView(track: track) {
                                    player.play(track: track, in: trackResults)
                                }
                            }
                        }

                        Section {
                            Spacer().frame(height: 60)
                        }
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(InsetGroupedListStyle())
                }
            }
            .navigationTitle("Tìm kiếm")
            .searchable(text: $query, prompt: "Nhập tên bài hát hoặc ca sĩ...")
            .onSubmit(of: .search) {
                Task { await performSearch() }
            }
            .onChange(of: query) { newValue in
                if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    hasSearched = false
                    trackResults = []
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func performSearch() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }

        isSearching = true
        hasSearched = true
        let settings = library.settings

        switch selectedFilter {
        case .songs:
            let primary = (try? await MusicSourceService.shared.searchITunes(
                query: q,
                country: searchRegion.countryCode,
                limit: 35
            )) ?? []
            if primary.isEmpty && searchRegion != .us {
                // Automatic fallback to US catalog for international artists
                trackResults = (try? await MusicSourceService.shared.searchITunes(
                    query: q,
                    country: "US",
                    limit: 35
                )) ?? []
            } else {
                trackResults = primary
            }

        case .audiusFull:
            trackResults = (try? await MusicSourceService.shared.searchAudius(query: q, limit: 30)) ?? []

        case .radio:
            trackResults = (try? await MusicSourceService.shared.searchRadio(query: q, limit: 25)) ?? []

        case .offline:
            let lower = q.lowercased()
            trackResults = library.downloadedTracks.filter { track in
                track.title.lowercased().contains(lower) ||
                track.artist.lowercased().contains(lower) ||
                track.album.lowercased().contains(lower)
            }

        case .subsonic:
            trackResults = (try? await MusicSourceService.shared.searchSubsonic(query: q, config: settings.subsonic)) ?? []
        }

        isSearching = false
    }
}
