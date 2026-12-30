import AppKit
import Foundation
import SwiftUI

extension DownloadTask {
    /// Clamped progress in [0.0, 1.0], safe against 0-byte or overshot completedLength.
    ///
    /// 媒体流（HLS / DASH）任务的 `totalLength` 通常为 0，需要改用 `media.progress`。
    var progressFraction: Double {
        if let media {
            if status == .complete {
                return 1.0
            }
            if media.live {
                return 0.0
            }
            if let progress = media.progress {
                return min(max(progress, 0.0), 1.0)
            }
        }
        guard totalLength > 0 else {
            return isDownloadComplete ? 1.0 : 0.0
        }
        let ratio = Double(completedLength) / Double(totalLength)
        return min(max(ratio, 0.0), 1.0)
    }

    var progressPercentageText: String {
        if media?.live == true && status != .complete {
            return String(localized: "直播")
        }
        return "\(Int((progressFraction * 100).rounded()))%"
    }

    /// 媒体流任务的进度摘要（字节 + 已下载时长 / 总时长）。
    ///
    /// 仅用于 `totalLength` 未知（为 0）的媒体任务，此时常规字节进度无法展示。
    var mediaProgressSummary: String? {
        guard let media = media, totalLength == 0 else { return nil }

        let bytePart: String? = media.downloadedLength > 0
            ? ByteCountFormatterUtil.string(fromByteCount: media.downloadedLength)
            : nil

        var durationPart: String?
        if !media.live, let totalMs = media.duration, totalMs > 0 {
            let completed = DurationFormatterUtil.string(fromSeconds: (media.completedDuration ?? 0) / 1000)
            let total = DurationFormatterUtil.string(fromSeconds: totalMs / 1000)
            durationPart = "\(completed) / \(total)"
        } else if let doneMs = media.completedDuration, doneMs > 0 {
            durationPart = DurationFormatterUtil.string(fromSeconds: doneMs / 1000)
        }

        let parts = [bytePart, durationPart].compactMap { $0 }
        if parts.isEmpty {
            return ByteCountFormatterUtil.string(fromByteCount: media.downloadedLength)
        }
        return parts.joined(separator: " · ")
    }

    var statusColor: Color {
        if isSeeding {
            return .green
        }
        switch status {
        case .active:
            return .accentColor
        case .waiting:
            return .orange
        case .paused:
            return .secondary
        case .complete:
            return .green
        case .error:
            return .red
        case .removed:
            return .secondary
        }
    }

    var statusIconName: String {
        if status == .error {
            return "exclamationmark.triangle.fill"
        }
        if isSeeding {
            return "arrow.up.circle.fill"
        }
        if status == .complete {
            return "checkmark.circle.fill"
        }
        if status == .paused {
            return "pause.circle.fill"
        }
        if status == .waiting {
            return "clock.fill"
        }
        if status == .active, media != nil {
            return media?.live == true ? "dot.radiowaves.left.and.right" : "film"
        }
        return bittorrent != nil ? "doc.zipper" : "arrow.down.circle.fill"
    }

    /// Resolves the best local URL to reveal in Finder (existing primary file -> existing directory -> nil).
    func revealURL(fileManager: FileManager = .default) -> URL? {
        if let firstPath = files.first?.path, !firstPath.isEmpty,
           fileManager.fileExists(atPath: firstPath) {
            return URL(fileURLWithPath: firstPath)
        }
        if !dir.isEmpty, fileManager.fileExists(atPath: dir) {
            return URL(fileURLWithPath: dir)
        }
        return nil
    }
}

extension DownloadFile {
    var progressFraction: Double {
        guard length > 0 else { return 0.0 }
        return min(max(Double(completedLength) / Double(length), 0.0), 1.0)
    }

    var fileName: String {
        let name = (path as NSString).lastPathComponent
        return name.isEmpty ? path : name
    }

    func existingURL(fileManager: FileManager = .default) -> URL? {
        guard !path.isEmpty, fileManager.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }
}

enum TaskFinderService {
    @MainActor
    static func reveal(url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @MainActor
    static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
