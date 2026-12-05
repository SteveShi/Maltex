import AppKit
import Foundation
import SwiftUI

extension DownloadTask {
    /// Clamped progress in [0.0, 1.0], safe against 0-byte or overshot completedLength.
    var progressFraction: Double {
        guard totalLength > 0 else {
            return isDownloadComplete ? 1.0 : 0.0
        }
        let ratio = Double(completedLength) / Double(totalLength)
        return min(max(ratio, 0.0), 1.0)
    }

    var progressPercentageText: String {
        "\(Int((progressFraction * 100).rounded()))%"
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
