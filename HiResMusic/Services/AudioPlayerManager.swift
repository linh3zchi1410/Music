import Foundation
import AVFoundation
import MediaPlayer
import UIKit

enum RepeatMode: String, CaseIterable {
    case off = "Tắt lặp lại"
    case all = "Lặp toàn bộ"
    case one = "Lặp 1 bài"

    var iconName: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    mutating func cycle() {
        switch self {
        case .off: self = .all
        case .all: self = .one
        case .one: self = .off
        }
    }
}

@MainActor
final class AudioPlayerManager: ObservableObject {
    @Published var currentTrack: Track?
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = 0
    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var repeatMode: RepeatMode = .off
    @Published var isShuffleEnabled: Bool = false
    @Published var playbackRate: Float = 1.0
    @Published var isPlayingOfflineCopy: Bool = false

    @Published var lyrics: LyricsResult?
    @Published var isLoadingLyrics: Bool = false

    @Published var sleepTimerSecondsRemaining: Int?
    @Published var sleepAfterCurrentTrack: Bool = false
    @Published var errorMessage: String?

    @Published var activeVideoTrack: Track?
    @Published var isFullPlayerPresented: Bool = false

    private weak var libraryStore: LibraryStore?
    private let player = AVPlayer()
    private var timeObserverToken: Any?
    private var itemEndObserver: NSObjectProtocol?
    private var itemFailedObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var sleepTimer: Timer?
    private var lyricsTask: Task<Void, Never>?
    private var cachedArtworkImage: UIImage?

    init(libraryStore: LibraryStore) {
        self.libraryStore = libraryStore
        configureAudioSession()
        configureRemoteCommands()
        addPeriodicTimeObserver()
    }

    deinit {
        if let token = timeObserverToken {
            player.removeTimeObserver(token)
        }
        if let obs = itemEndObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = itemFailedObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        sleepTimer?.invalidate()
    }

    // MARK: - Audio Session & Remote Commands

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // Audio session configuration error handled gracefully
        }
    }

    private func configureRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }

        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }

        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }

        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.nextTrack() }
            return .success
        }

        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previousTrack() }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    private func addPeriodicTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] cmTime in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let secs = CMTimeGetSeconds(cmTime)
                if secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let item = self.player.currentItem {
                    let dur = CMTimeGetSeconds(item.duration)
                    if dur.isFinite && dur > 0 {
                        self.duration = dur
                    }
                    self.isBuffering = item.isPlaybackBufferEmpty && self.isPlaying
                }
            }
        }
    }

    // MARK: - Playback Control

    func play(track: Track, in trackList: [Track]? = nil) {
        if track.mediaKind == .video {
            pause()
            activeVideoTrack = track
            return
        }

        if let list = trackList, !list.isEmpty {
            let audioOnly = list.filter { $0.mediaKind == .audio }
            if let idx = audioOnly.firstIndex(where: { $0.id == track.id }) {
                queue = audioOnly
                currentIndex = idx
            } else {
                queue = [track]
                currentIndex = 0
            }
        } else if let idx = queue.firstIndex(where: { $0.id == track.id }) {
            currentIndex = idx
        } else {
            queue = [track]
            currentIndex = 0
        }

        loadAndPlayCurrentTrack()
        isFullPlayerPresented = true
    }

    func enqueueNext(_ track: Track) {
        guard track.mediaKind == .audio else { return }
        if queue.isEmpty {
            play(track: track)
            return
        }
        let insertIndex = min(currentIndex + 1, queue.count)
        queue.insert(track, at: insertIndex)
    }

    func appendToQueue(_ track: Track) {
        guard track.mediaKind == .audio else { return }
        if queue.isEmpty {
            play(track: track)
            return
        }
        queue.append(track)
    }

    func removeFromQueue(at offsets: IndexSet) {
        for idx in offsets.sorted(by: >) {
            guard queue.indices.contains(idx) else { continue }
            if idx == currentIndex { continue }
            queue.remove(at: idx)
            if idx < currentIndex {
                currentIndex -= 1
            }
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        let currentId = currentTrack?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let cid = currentId, let newIdx = queue.firstIndex(where: { $0.id == cid }) {
            currentIndex = newIdx
        }
    }

    func jumpToQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        loadAndPlayCurrentTrack()
    }

    private func loadAndPlayCurrentTrack() {
        guard queue.indices.contains(currentIndex) else { return }
        let track = queue[currentIndex]

        errorMessage = nil
        currentTrack = track
        currentTime = 0
        duration = track.duration
        isBuffering = true
        cachedArtworkImage = nil

        // Resolve offline local copy first, else stream URL
        let playbackURL: URL?
        if let localURL = libraryStore?.localFileURL(for: track) {
            playbackURL = localURL
            isPlayingOfflineCopy = true
        } else {
            playbackURL = URL(string: track.streamURLString)
            isPlayingOfflineCopy = false
        }

        guard let url = playbackURL else {
            errorMessage = "Đường dẫn phát nhạc không hợp lệ."
            isBuffering = false
            return
        }

        removeItemObservers()
        let playerItem = AVPlayerItem(url: url)

        statusObservation = playerItem.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                switch item.status {
                case .readyToPlay:
                    self.isBuffering = false
                    let dur = CMTimeGetSeconds(item.duration)
                    if dur.isFinite && dur > 0 {
                        self.duration = dur
                    }
                    self.updateNowPlayingInfo()
                case .failed:
                    self.isBuffering = false
                    self.isPlaying = false
                    self.errorMessage = item.error?.localizedDescription ?? "Không thể phát bài hát này."
                default:
                    break
                }
            }
        }

        itemEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTrackDidFinish()
            }
        }

        itemFailedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: playerItem,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isPlaying = false
                self?.isBuffering = false
                self?.errorMessage = "Mất kết nối trong khi phát."
            }
        }

        player.replaceCurrentItem(with: playerItem)
        player.play()
        player.rate = playbackRate
        isPlaying = true

        libraryStore?.recordPlayed(track)
        updateNowPlayingInfo()
        loadArtworkForLockScreen(track: track)
        loadLyricsForCurrentTrack(track: track)
    }

    private func removeItemObservers() {
        statusObservation?.invalidate()
        statusObservation = nil
        if let obs = itemEndObserver {
            NotificationCenter.default.removeObserver(obs)
            itemEndObserver = nil
        }
        if let obs = itemFailedObserver {
            NotificationCenter.default.removeObserver(obs)
            itemFailedObserver = nil
        }
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlayingInfo()
    }

    func resume() {
        guard currentTrack != nil else { return }
        configureAudioSession()
        player.play()
        player.rate = playbackRate
        isPlaying = true
        updateNowPlayingInfo()
    }

    func seek(to seconds: Double) {
        guard let track = currentTrack, !track.isLiveStream else { return }
        let clamped = max(0, min(seconds, max(duration, 1)))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.currentTime = clamped
                self?.updateNowPlayingInfo()
            }
        }
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            player.rate = rate
        }
        updateNowPlayingInfo()
    }

    func nextTrack() {
        guard !queue.isEmpty else { return }
        if isShuffleEnabled && queue.count > 1 {
            var nextIdx = Int.random(in: 0..<queue.count)
            while nextIdx == currentIndex {
                nextIdx = Int.random(in: 0..<queue.count)
            }
            currentIndex = nextIdx
            loadAndPlayCurrentTrack()
            return
        }

        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrentTrack()
        } else if repeatMode == .all {
            currentIndex = 0
            loadAndPlayCurrentTrack()
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previousTrack() {
        guard !queue.isEmpty else { return }
        if currentTime > 3.5 && !(currentTrack?.isLiveStream ?? false) {
            seek(to: 0)
            return
        }
        if currentIndex > 0 {
            currentIndex -= 1
            loadAndPlayCurrentTrack()
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            loadAndPlayCurrentTrack()
        } else {
            seek(to: 0)
        }
    }

    private func handleTrackDidFinish() {
        if sleepAfterCurrentTrack {
            sleepAfterCurrentTrack = false
            pause()
            return
        }
        if repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }
        nextTrack()
    }

    // MARK: - Lyrics

    func loadLyricsForCurrentTrack(track: Track) {
        lyricsTask?.cancel()
        lyrics = nil

        guard libraryStore?.settings.autoFetchLyrics ?? true else {
            isLoadingLyrics = false
            return
        }

        isLoadingLyrics = true
        let lrcDir = libraryStore?.lyricsDirectory ?? FileManager.default.temporaryDirectory
        lyricsTask = Task {
            let result = await LyricsService.shared.fetchLyrics(for: track, localDirectory: lrcDir)
            if !Task.isCancelled && self.currentTrack?.id == track.id {
                self.lyrics = result
                self.isLoadingLyrics = false
            }
        }
    }

    func saveManualLyrics(_ text: String) {
        guard let track = currentTrack, let dir = libraryStore?.lyricsDirectory else { return }
        let saved = LyricsService.shared.saveCustomLyrics(text, for: track, localDirectory: dir)
        lyrics = saved
    }

    func activeLyricLineIndex() -> Int? {
        guard let lines = lyrics?.syncedLines, !lines.isEmpty else { return nil }
        var activeIdx: Int?
        for (idx, line) in lines.enumerated() {
            if currentTime + 0.15 >= line.time {
                activeIdx = idx
            } else {
                break
            }
        }
        return activeIdx
    }

    // MARK: - Sleep Timer

    func setSleepTimer(minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepAfterCurrentTrack = false

        guard let mins = minutes, mins > 0 else {
            sleepTimerSecondsRemaining = nil
            return
        }

        sleepTimerSecondsRemaining = mins * 60
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, let rem = self.sleepTimerSecondsRemaining else { return }
                if rem <= 1 {
                    self.sleepTimer?.invalidate()
                    self.sleepTimer = nil
                    self.sleepTimerSecondsRemaining = nil
                    self.pause()
                } else {
                    self.sleepTimerSecondsRemaining = rem - 1
                }
            }
        }
    }

    func setSleepAfterCurrentTrack() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerSecondsRemaining = nil
        sleepAfterCurrentTrack = true
    }

    // MARK: - Lock Screen / Control Center Now Playing

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0,
            MPNowPlayingInfoPropertyIsLiveStream: track.isLiveStream
        ]
        if duration > 0 && !track.isLiveStream {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let image = cachedArtworkImage {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtworkForLockScreen(track: Track) {
        guard let url = track.artworkURL else { return }
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let img = UIImage(data: data), self.currentTrack?.id == track.id {
                    self.cachedArtworkImage = img
                    self.updateNowPlayingInfo()
                }
            } catch {
                // Ignore artwork fetch failures
            }
        }
    }
}
