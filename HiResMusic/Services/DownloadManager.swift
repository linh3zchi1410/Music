import Foundation
import AVFoundation

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    @Published var activeDownloads: [String: ActiveDownload] = [:]
    @Published var lastNotice: String?

    private weak var libraryStore: LibraryStore?
    private var urlSession: URLSession!
    private var taskIdToTrackId: [Int: String] = [:]
    private var downloadTasks: [String: URLSessionDownloadTask] = [:]
    private let offlineDir: URL

    init(libraryStore: LibraryStore) {
        self.libraryStore = libraryStore
        self.offlineDir = libraryStore.offlineDirectory
        super.init()
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = [
            "User-Agent": "HiResMusic-iOS/1.0"
        ]
        self.urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    var sortedActiveDownloads: [ActiveDownload] {
        activeDownloads.values.sorted { $0.track.title < $1.track.title }
    }

    func startDownload(track: Track, quality: AudioQualityOption? = nil) {
        guard !track.isLiveStream else {
            lastNotice = "Không thể tải xuống luồng Radio trực tiếp."
            return
        }

        let chosenQuality: AudioQualityOption?
        if let q = quality {
            chosenQuality = q
        } else {
            chosenQuality = pickPreferredQuality(for: track)
        }

        guard let option = chosenQuality, let url = URL(string: option.urlString) else {
            lastNotice = "Bài hát này không hỗ trợ tải xuống từ nguồn hiện tại."
            return
        }

        if activeDownloads[track.id]?.status == .downloading {
            return
        }

        let task = urlSession.downloadTask(with: url)
        taskIdToTrackId[task.taskIdentifier] = track.id
        downloadTasks[track.id] = task

        activeDownloads[track.id] = ActiveDownload(
            id: track.id,
            track: track,
            quality: option,
            progress: 0,
            bytesWritten: 0,
            totalBytes: option.fileSizeBytes ?? 0,
            status: .downloading,
            errorMessage: nil
        )
        task.resume()
    }

    func cancelDownload(trackId: String) {
        downloadTasks[trackId]?.cancel()
        downloadTasks.removeValue(forKey: trackId)
        activeDownloads.removeValue(forKey: trackId)
    }

    /// Downloads a direct, open-licensed or personal media file URL (FLAC, MP3, M4A, WAV, MP4, MOV).
    func downloadDirectMediaURL(urlString: String, customTitle: String, customArtist: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host?.lowercased() else {
            lastNotice = "URL không hợp lệ. Vui lòng nhập đường dẫn trực tiếp (http/https) tới tệp nhạc hoặc video."
            return
        }

        let restrictedHosts = ["youtube.com", "youtu.be", "music.youtube.com", "spotify.com", "music.apple.com"]
        if restrictedHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            lastNotice = "Ứng dụng không hỗ trợ tải từ các nền tảng có bảo vệ bản quyền như YouTube/Spotify. Vui lòng dùng nguồn mở (Internet Archive, Audius, Subsonic) hoặc URL tệp trực tiếp của bạn."
            return
        }

        let ext = url.pathExtension.lowercased()
        let allowedAudio: Set<String> = ["flac", "mp3", "m4a", "wav", "aac", "ogg", "alac"]
        let allowedVideo: Set<String> = ["mp4", "mov", "m4v"]

        let isVideo = allowedVideo.contains(ext)
        let finalExt = (allowedAudio.contains(ext) || isVideo) ? ext : "mp3"
        let title = customTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (url.deletingPathExtension().lastPathComponent.removingPercentEncoding ?? "Media File")
            : customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = customArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? host
            : customArtist.trimmingCharacters(in: .whitespacesAndNewlines)

        let id = "direct_\(UUID().uuidString.prefix(10))"
        let label = isVideo ? "Video \(finalExt.uppercased())" : "\(finalExt.uppercased()) Direct"
        let qualityOption = AudioQualityOption(
            id: "\(id)_orig",
            label: label,
            format: finalExt,
            bitrateKbps: nil,
            fileSizeBytes: nil,
            urlString: trimmed
        )

        let track = Track(
            id: id,
            title: title,
            artist: artist,
            album: "Tải từ URL trực tiếp",
            duration: 0,
            artworkURLString: nil,
            streamURLString: trimmed,
            downloadURLString: trimmed,
            source: .directURL,
            mediaKind: isVideo ? .video : .audio,
            qualityLabel: label,
            fileExtension: finalExt,
            isDownloadable: true,
            isLiveStream: false,
            availableQualities: [qualityOption]
        )

        startDownload(track: track, quality: qualityOption)
    }

    /// Imports local audio/video files (FLAC, ALAC, WAV, MP3, M4A, MP4, MOV) or LRC lyrics via iOS Files picker.
    func importLocalFiles(urls: [URL]) async {
        guard let store = libraryStore else { return }
        var importedCount = 0

        for url in urls {
            let needsAccess = url.startAccessingSecurityScopedResource()
            defer {
                if needsAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let ext = url.pathExtension.lowercased()
            let fileName = url.lastPathComponent

            if ext == "lrc" {
                let dest = store.lyricsDirectory.appendingPathComponent(fileName)
                try? FileManager.default.removeItem(at: dest)
                if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                    importedCount += 1
                }
                continue
            }

            let uniqueName = "\(UUID().uuidString.prefix(8))_\(fileName)"
            let destURL = offlineDir.appendingPathComponent(uniqueName)
            do {
                try FileManager.default.copyItem(at: url, to: destURL)
                let asset = AVURLAsset(url: destURL)
                let durationSeconds = CMTimeGetSeconds(asset.duration)
                let validDuration = durationSeconds.isFinite && durationSeconds > 0 ? durationSeconds : 0

                var title = url.deletingPathExtension().lastPathComponent
                var artist = "Tệp cục bộ"
                var album = "Nhập từ Tệp"

                for item in asset.commonMetadata {
                    if item.commonKey == .commonKeyTitle, let val = item.stringValue, !val.isEmpty {
                        title = val
                    } else if item.commonKey == .commonKeyArtist, let val = item.stringValue, !val.isEmpty {
                        artist = val
                    } else if item.commonKey == .commonKeyAlbumName, let val = item.stringValue, !val.isEmpty {
                        album = val
                    }
                }

                let isVideo = ["mp4", "mov", "m4v"].contains(ext)
                let qualityLabel: String
                switch ext {
                case "flac": qualityLabel = "FLAC Lossless"
                case "wav": qualityLabel = "WAV Lossless"
                case "alac": qualityLabel = "ALAC Lossless"
                case "mp4", "mov", "m4v": qualityLabel = "Video \(ext.uppercased())"
                default: qualityLabel = "Local \(ext.uppercased())"
                }

                let track = Track(
                    id: "local_\(UUID().uuidString)",
                    title: title,
                    artist: artist,
                    album: album,
                    duration: validDuration,
                    artworkURLString: nil,
                    streamURLString: destURL.absoluteString,
                    downloadURLString: nil,
                    source: .local,
                    mediaKind: isVideo ? .video : .audio,
                    qualityLabel: qualityLabel,
                    fileExtension: ext.isEmpty ? "mp3" : ext,
                    isDownloadable: false,
                    isLiveStream: false,
                    availableQualities: [],
                    localFileName: uniqueName
                )
                store.addDownloadedTrack(track)
                importedCount += 1
            } catch {
                lastNotice = "Lỗi nhập tệp \(fileName): \(error.localizedDescription)"
            }
        }

        if importedCount > 0 {
            lastNotice = "Đã nhập thành công \(importedCount) tệp vào thư viện offline."
        }
    }

    private func pickPreferredQuality(for track: Track) -> AudioQualityOption? {
        let options = track.downloadOptions
        guard !options.isEmpty else { return nil }
        let pref = libraryStore?.settings.preferredQuality ?? .lossless

        switch pref {
        case .lossless:
            return options.first(where: { $0.format == "flac" || $0.format == "wav" }) ?? options.first
        case .high:
            return options.first(where: { $0.format == "mp3" || ($0.bitrateKbps ?? 0) >= 256 }) ?? options.first
        case .standard:
            return options.last ?? options.first
        }
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskId = downloadTask.taskIdentifier
        let progress = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0.0

        Task { @MainActor [weak self] in
            guard let self = self,
                  let trackId = self.taskIdToTrackId[taskId],
                  var item = self.activeDownloads[trackId] else { return }
            item.progress = min(max(progress, 0), 1)
            item.bytesWritten = totalBytesWritten
            if totalBytesExpectedToWrite > 0 {
                item.totalBytes = totalBytesExpectedToWrite
            }
            item.status = .downloading
            self.activeDownloads[trackId] = item
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskId = downloadTask.taskIdentifier
        // Synchronously move downloaded temp file before iOS deletes it
        let tempFileName = "dl_\(UUID().uuidString)"
        let stagingURL = offlineDir.appendingPathComponent(tempFileName)
        let moveSuccess: Bool
        do {
            try FileManager.default.moveItem(at: location, to: stagingURL)
            moveSuccess = true
        } catch {
            moveSuccess = false
        }

        Task { @MainActor [weak self] in
            guard let self = self,
                  let trackId = self.taskIdToTrackId[taskId],
                  let item = self.activeDownloads[trackId] else {
                try? FileManager.default.removeItem(at: stagingURL)
                return
            }

            self.taskIdToTrackId.removeValue(forKey: taskId)
            self.downloadTasks.removeValue(forKey: trackId)

            guard moveSuccess else {
                var failed = item
                failed.status = .failed
                failed.errorMessage = "Không thể lưu tệp vào bộ nhớ."
                self.activeDownloads[trackId] = failed
                return
            }

            let safeBase = trackId.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "_", options: .regularExpression)
            let ext = item.quality.format.isEmpty ? item.track.fileExtension : item.quality.format
            let finalName = "\(safeBase).\(ext)"
            let finalURL = self.offlineDir.appendingPathComponent(finalName)
            try? FileManager.default.removeItem(at: finalURL)

            do {
                try FileManager.default.moveItem(at: stagingURL, to: finalURL)
                var savedTrack = item.track
                savedTrack.localFileName = finalName
                savedTrack.fileExtension = ext
                savedTrack.qualityLabel = item.quality.label

                if savedTrack.duration <= 0 {
                    let asset = AVURLAsset(url: finalURL)
                    let dur = CMTimeGetSeconds(asset.duration)
                    if dur.isFinite && dur > 0 {
                        savedTrack.duration = dur
                    }
                }

                self.libraryStore?.addDownloadedTrack(savedTrack)
                self.activeDownloads.removeValue(forKey: trackId)
                self.lastNotice = "Đã tải xong: \(savedTrack.title) (\(item.quality.label))"
            } catch {
                try? FileManager.default.removeItem(at: stagingURL)
                var failed = item
                failed.status = .failed
                failed.errorMessage = error.localizedDescription
                self.activeDownloads[trackId] = failed
            }
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error = error else { return }
        let taskId = task.taskIdentifier
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }

        Task { @MainActor [weak self] in
            guard let self = self,
                  let trackId = self.taskIdToTrackId[taskId],
                  var item = self.activeDownloads[trackId] else { return }
            self.taskIdToTrackId.removeValue(forKey: taskId)
            self.downloadTasks.removeValue(forKey: trackId)
            item.status = .failed
            item.errorMessage = error.localizedDescription
            self.activeDownloads[trackId] = item
        }
    }
}
