import SwiftUI

@main
struct HiResMusicApp: App {
    @StateObject private var libraryStore: LibraryStore
    @StateObject private var downloadManager: DownloadManager
    @StateObject private var audioPlayerManager: AudioPlayerManager

    init() {
        let store = LibraryStore()
        _libraryStore = StateObject(wrappedValue: store)
        _downloadManager = StateObject(wrappedValue: DownloadManager(libraryStore: store))
        _audioPlayerManager = StateObject(wrappedValue: AudioPlayerManager(libraryStore: store))
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(libraryStore)
                .environmentObject(downloadManager)
                .environmentObject(audioPlayerManager)
                .preferredColorScheme(.dark)
        }
    }
}
