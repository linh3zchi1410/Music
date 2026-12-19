import Foundation

enum DownloadStatus: String, Codable {
    case queued = "Đang chờ"
    case downloading = "Đang tải"
    case completed = "Hoàn tất"
    case failed = "Thất bại"
}

struct ActiveDownload: Identifiable {
    let id: String
    let track: Track
    let quality: AudioQualityOption
    var progress: Double
    var bytesWritten: Int64
    var totalBytes: Int64
    var status: DownloadStatus
    var errorMessage: String?

    var formattedProgress: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useKB]
        formatter.countStyle = .file
        if totalBytes > 0 {
            return "\(formatter.string(fromByteCount: bytesWritten)) / \(formatter.string(fromByteCount: totalBytes))"
        } else if bytesWritten > 0 {
            return formatter.string(fromByteCount: bytesWritten)
        }
        return status.rawValue
    }
}
