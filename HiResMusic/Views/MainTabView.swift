import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var player: AudioPlayerManager
    @EnvironmentObject var library: LibraryStore

    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                DiscoverView()
                    .tabItem {
                        Label("Khám phá", systemImage: "sparkles")
                    }
                    .tag(0)

                SearchView()
                    .tabItem {
                        Label("Tìm kiếm", systemImage: "magnifyingglass")
                    }
                    .tag(1)

                LibraryView()
                    .tabItem {
                        Label("Thư viện", systemImage: "music.note.house.fill")
                    }
                    .tag(2)

                DownloadsView()
                    .tabItem {
                        Label("Offline", systemImage: "arrow.down.circle.fill")
                    }
                    .tag(3)

                SettingsView()
                    .tabItem {
                        Label("Cài đặt", systemImage: "gearshape.fill")
                    }
                    .tag(4)
            }
            .accentColor(.pink)

            // Floating Mini Player Bar positioned cleanly above the Tab Bar
            if player.currentTrack != nil {
                MiniPlayerBar {
                    player.isFullPlayerPresented = true
                }
                .padding(.bottom, 50)
            }
        }
        .sheet(isPresented: $player.isFullPlayerPresented) {
            FullPlayerView()
        }
        .sheet(item: $player.activeVideoTrack) { videoTrack in
            if let localURL = library.localFileURL(for: videoTrack) {
                VideoPlayerSheet(track: videoTrack, mediaURL: localURL)
            } else if let remoteURL = URL(string: videoTrack.streamURLString) {
                VideoPlayerSheet(track: videoTrack, mediaURL: remoteURL)
            }
        }
    }
}
