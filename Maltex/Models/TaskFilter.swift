import Foundation
import SwiftUI

enum TaskFilter: String, CaseIterable, Identifiable, Hashable {
    case all
    case downloading
    case uploading
    case waiting
    case paused
    case stopped
    case completed

    var id: String { rawValue }

    static let transferFilters: [TaskFilter] = [.all, .downloading, .uploading, .waiting]
    static let recordFilters: [TaskFilter] = [.paused, .stopped, .completed]

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .all: return "所有任务"
        case .downloading: return "正在下载"
        case .uploading: return "正在上传"
        case .waiting: return "等待下载"
        case .paused: return "已暂停"
        case .stopped: return "已停止"
        case .completed: return "已完成"
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "tray.2"
        case .downloading: return "arrow.down.circle"
        case .uploading: return "arrow.up.circle"
        case .waiting: return "clock"
        case .paused: return "pause.circle"
        case .stopped: return "exclamationmark.circle"
        case .completed: return "checkmark.circle"
        }
    }

    var emptyTitle: LocalizedStringKey {
        switch self {
        case .all: return "暂无任务"
        case .downloading: return "暂无正在下载的任务"
        case .uploading: return "暂无正在上传的任务"
        case .waiting: return "暂无等待中的任务"
        case .paused: return "暂无已暂停的任务"
        case .stopped: return "暂无已停止的任务"
        case .completed: return "暂无已完成的任务"
        }
    }

    var emptyDescription: LocalizedStringKey {
        switch self {
        case .all, .downloading:
            return "点击上方“+”按钮或拖入 .torrent 文件开始下载"
        default:
            return "该分类下目前没有下载任务"
        }
    }

    var showsPrimaryAddActionWhenEmpty: Bool {
        self == .all || self == .downloading
    }

    func matches(_ task: DownloadTask) -> Bool {
        switch self {
        case .all:
            return true
        case .downloading:
            return task.status == .active && !task.isSeeding
        case .uploading:
            return task.isSeeding
        case .waiting:
            return task.status == .waiting
        case .paused:
            return task.status == .paused
        case .stopped:
            return task.status == .error
        case .completed:
            return task.isDownloadComplete
        }
    }

    func filter(_ tasks: [DownloadTask], searchText: String = "") -> [DownloadTask] {
        let base = tasks.filter { matches($0) }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched: [DownloadTask]
        if query.isEmpty {
            searched = base
        } else {
            searched = base.filter { Self.matchesSearchQuery($0, query: query) }
        }

        if self == .completed {
            return searched.sorted { ($0.completedDate ?? .distantPast) > ($1.completedDate ?? .distantPast) }
        }
        return searched
    }

    func count(in tasks: [DownloadTask]) -> Int {
        tasks.reduce(into: 0) { count, task in
            if matches(task) {
                count += 1
            }
        }
    }

    static func matchesSearchQuery(_ task: DownloadTask, query: String) -> Bool {
        if task.displayName.localizedCaseInsensitiveContains(query) {
            return true
        }
        if task.dir.localizedCaseInsensitiveContains(query) {
            return true
        }
        return false
    }
}
