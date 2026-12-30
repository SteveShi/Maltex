import Foundation
import SwiftUI

struct DownloadTask: Identifiable, Codable, Hashable {
    var gid: String
    var status: TaskStatus
    var totalLength: Int64
    var completedLength: Int64
    var uploadLength: Int64
    var downloadSpeed: Int64
    var uploadSpeed: Int64
    var infoHash: String?
    var numSeeders: Int?
    var connections: Int
    var seeder: Bool
    var pieceLength: Int64?
    var numPieces: Int?
    var bitfield: String?
    var verifiedLength: Int64?
    var verifyIntegrityPending: Bool
    var errorCode: String?
    var errorMessage: String?
    var followedBy: [String]?
    var belongsTo: String?
    var dir: String
    var files: [DownloadFile]
    var bittorrent: BittorrentInfo?
    var ed2k: Ed2kInfo?
    /// aria2-next 媒体流下载（HLS/DASH）状态，仅 aria2-next 返回。
    var media: MediaInfo?

    // 由 TaskStore 在合并时注入，不参与 RPC 解码与历史持久化。
    var addedDate: Date?
    var completedDate: Date?

    var id: String { gid }

    /// 下载出错时的本地化错误描述。
    var localizedErrorDescription: String? {
        guard status == .error else { return nil }
        if let msg = errorMessage, !msg.isEmpty { return msg }
        if let code = errorCode, !code.isEmpty {
            return String(format: String(localized: "错误代码: %@"), code)
        }
        return String(localized: "下载出错")
    }

    /// 预计剩余下载时间（秒）；仅在下载中且速度有效时可用。
    var remainingSeconds: Int64? {
        guard status == .active, !hasFinishedDownloading, downloadSpeed > 0, totalLength > 0 else { return nil }
        let remaining = totalLength - completedLength
        guard remaining > 0 else { return nil }
        return remaining / downloadSpeed
    }

    /// 文件内容是否已经下载完成。BT 任务在做种阶段仍可能保持 active。
    var hasFinishedDownloading: Bool {
        totalLength > 0 && completedLength >= totalLength
    }

    /// BT 下载完成后仍处于 active 的做种/上传阶段。
    var isSeeding: Bool {
        bittorrent != nil && status == .active && (seeder || hasFinishedDownloading)
    }

    /// 用户视角的下载完成：做种中的 BT 任务也已经完成下载。
    var isDownloadComplete: Bool {
        status == .complete || isSeeding
    }

    var localizedDisplayStatusName: String {
        isSeeding ? String(localized: "正在上传") : status.localizedName
    }

    /// 任务友好展示名称（按 BT 名称 -> 简洁文件名 -> 解码后的 URL 文件名 优先顺序提取，自动去除 16/40/64 位 Hex ID 干扰）。
    var displayName: String {
        if let btName = bittorrent?.info?.name, !btName.isEmpty {
            return btName
        }
        if let path = files.first?.path, !path.isEmpty {
            let lastComponent = (path as NSString).lastPathComponent
            let isHexId = lastComponent.range(
                of: "^[0-9a-fA-F]{16}$|^[0-9a-fA-F]{40}$|^[0-9a-fA-F]{64}$",
                options: .regularExpression
            ) != nil
            if !isHexId && !lastComponent.isEmpty {
                return lastComponent
            }
        }
        if let uri = files.first?.uris.first?.uri,
           let decodedUri = uri.removingPercentEncoding,
           let basePart = decodedUri.components(separatedBy: "?").first?.components(separatedBy: "#").first,
           let lastComponent = basePart.components(separatedBy: "/").last,
           !lastComponent.isEmpty {
            return lastComponent
        }
        return String(localized: "未知任务")
    }

    /// 可分享链接：优先用 aria2-next 2.4.4+ 提供的字段，BT 任务可由 infoHash 兜底构造磁力链接。
    var shareLink: String? {
        if let magnet = bittorrent?.magnetLink, !magnet.isEmpty { return magnet }
        if let link = ed2k?.ed2kLink, !link.isEmpty { return link }
        if bittorrent != nil, let hash = infoHash, !hash.isEmpty {
            return "magnet:?xt=urn:btih:\(hash)"
        }
        return nil
    }

    /// 直链下载源地址（HTTP/FTP 等），去重，用于"复制下载链接"。
    var downloadURLs: [String] {
        let directSchemes: Set<String> = ["http", "https", "ftp", "ftps", "sftp"]
        var seen = Set<String>()
        var result: [String] = []
        for file in files {
            for entry in file.uris {
                let uri = entry.uri
                guard !uri.isEmpty, !seen.contains(uri),
                    let scheme = URL(string: uri)?.scheme?.lowercased(),
                    directSchemes.contains(scheme)
                else { continue }
                seen.insert(uri)
                result.append(uri)
            }
        }
        return result
    }

    var isBitTorrent: Bool {
        bittorrent != nil || !(infoHash ?? "").isEmpty
    }

    var protocolBadgeText: String? {
        // 媒体流（HLS / DASH）优先展示其协议名
        if let mediaProtocol = media?.protocolName, !mediaProtocol.isEmpty {
            return mediaProtocol.uppercased()
        }
        if bittorrent != nil {
            return "BT"
        }
        if let hash = infoHash, !hash.isEmpty {
            return "Magnet"
        }
        if ed2k != nil {
            return "ED2K"
        }
        if let first = downloadURLs.first,
           let scheme = URL(string: first)?.scheme?.lowercased() {
            switch scheme {
            case "http", "https":
                return "HTTP"
            case "ftp", "ftps", "sftp":
                return "FTP"
            default:
                return nil
            }
        }
        return nil
    }

    var shareRatio: Double? {
        if completedLength > 0 {
            return Double(uploadLength) / Double(completedLength)
        }
        if totalLength > 0 && uploadLength > 0 {
            return Double(uploadLength) / Double(totalLength)
        }
        return nil
    }

    var canEditFileSelection: Bool {
        bittorrent != nil
            && files.count > 1
            && (status == .active || status == .waiting || status == .paused)
    }

    /// 是否为正在进行的直播（无限时长）媒体任务。
    var isLiveMedia: Bool {
        media?.live == true
    }

    /// 是否可以由用户手动结束直播录制（`aria2.finishMedia`）。
    var canFinishLiveMedia: Bool {
        media?.live == true && (status == .active || status == .paused || status == .error)
    }

    /// 是否可以移动到其他下载目录（`aria2.moveDownload`）。
    var canMoveDownload: Bool {
        !isDownloadComplete && (status == .active || status == .waiting || status == .paused)
    }

    var trackerTiers: [[String]] {
        (bittorrent?.announceList ?? []).compactMap { tier in
            let cleaned = tier
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return cleaned.isEmpty ? nil : cleaned
        }
    }

    // Hashable/Equatable based on gid and key progress fields to ensure UI refresh
    static func == (lhs: DownloadTask, rhs: DownloadTask) -> Bool {
        lhs.gid == rhs.gid &&
        lhs.status == rhs.status &&
        lhs.totalLength == rhs.totalLength &&
        lhs.completedLength == rhs.completedLength &&
        lhs.uploadLength == rhs.uploadLength &&
        lhs.downloadSpeed == rhs.downloadSpeed &&
        lhs.uploadSpeed == rhs.uploadSpeed &&
        lhs.connections == rhs.connections &&
        lhs.numSeeders == rhs.numSeeders &&
        lhs.seeder == rhs.seeder &&
        lhs.bitfield == rhs.bitfield &&
        lhs.verifiedLength == rhs.verifiedLength &&
        lhs.verifyIntegrityPending == rhs.verifyIntegrityPending &&
        lhs.files == rhs.files &&
        lhs.bittorrent?.info?.name == rhs.bittorrent?.info?.name &&
        lhs.media == rhs.media &&
        lhs.addedDate == rhs.addedDate &&
        lhs.completedDate == rhs.completedDate
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(gid)
    }

    enum CodingKeys: String, CodingKey {
        case gid, status, totalLength, completedLength, uploadLength
        case downloadSpeed, uploadSpeed, infoHash, numSeeders, connections
        case seeder, pieceLength, numPieces, bitfield, verifiedLength, verifyIntegrityPending
        case errorCode, errorMessage, followedBy, belongsTo, dir, files, bittorrent, ed2k, media
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gid = try container.decode(String.self, forKey: .gid)
        status = try container.decode(TaskStatus.self, forKey: .status)

        // Helper to decode string as Int64
        func decodeInt64(_ key: CodingKeys) -> Int64 {
            if let str = try? container.decode(String.self, forKey: key) {
                return Int64(str) ?? 0
            }
            return (try? container.decode(Int64.self, forKey: key)) ?? 0
        }

        func decodeOptionalInt64(_ key: CodingKeys) -> Int64? {
            if let str = try? container.decode(String.self, forKey: key) {
                return Int64(str)
            }
            return try? container.decode(Int64.self, forKey: key)
        }

        func decodeInt(_ key: CodingKeys) -> Int {
            if let str = try? container.decode(String.self, forKey: key) {
                return Int(str) ?? 0
            }
            return (try? container.decode(Int.self, forKey: key)) ?? 0
        }

        func decodeOptionalInt(_ key: CodingKeys) -> Int? {
            if let str = try? container.decode(String.self, forKey: key) {
                return Int(str)
            }
            return try? container.decode(Int.self, forKey: key)
        }

        totalLength = decodeInt64(.totalLength)
        completedLength = decodeInt64(.completedLength)
        uploadLength = decodeInt64(.uploadLength)
        downloadSpeed = decodeInt64(.downloadSpeed)
        uploadSpeed = decodeInt64(.uploadSpeed)
        connections = decodeInt(.connections)
        seeder = Self.decodeBool(from: container, forKey: .seeder)
        pieceLength = decodeOptionalInt64(.pieceLength)
        numPieces = decodeOptionalInt(.numPieces)
        bitfield = try container.decodeIfPresent(String.self, forKey: .bitfield)
        verifiedLength = decodeOptionalInt64(.verifiedLength)
        verifyIntegrityPending = Self.decodeBool(from: container, forKey: .verifyIntegrityPending)

        infoHash = try container.decodeIfPresent(String.self, forKey: .infoHash)
        numSeeders = decodeOptionalInt(.numSeeders)
        errorCode = try container.decodeIfPresent(String.self, forKey: .errorCode)
        errorMessage = try container.decodeIfPresent(String.self, forKey: .errorMessage)
        if let list = try? container.decode([String].self, forKey: .followedBy) {
            followedBy = list
        } else if let single = try? container.decode(String.self, forKey: .followedBy) {
            followedBy = [single]
        } else {
            followedBy = nil
        }
        belongsTo = try container.decodeIfPresent(String.self, forKey: .belongsTo)
        dir = try container.decode(String.self, forKey: .dir)
        files = try container.decode([DownloadFile].self, forKey: .files)
        bittorrent = try container.decodeIfPresent(BittorrentInfo.self, forKey: .bittorrent)
        ed2k = try container.decodeIfPresent(Ed2kInfo.self, forKey: .ed2k)
        media = try? container.decodeIfPresent(MediaInfo.self, forKey: .media)
    }

    private static func decodeBool(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Bool {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let string = try? container.decode(String.self, forKey: key) {
            return string.lowercased() == "true"
        }
        return false
    }

    enum TaskStatus: String, Codable {
        case active
        case waiting
        case paused
        case error
        case complete
        case removed

        var localizedName: String {
            switch self {
            case .active: return String(localized: "正在下载")
            case .waiting: return String(localized: "等待下载")
            case .paused: return String(localized: "已暂停")
            case .error: return String(localized: "错误")
            case .complete: return String(localized: "已完成")
            case .removed: return String(localized: "已移除")
            }
        }
    }
}

struct DownloadFile: Codable, Hashable {
    /// BT 文件优先级（aria2-next v3 的 `bt-file-priority` 选项）。
    enum FilePriority: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
        case off
        case normal
        case high
        case top

        var id: String { rawValue }

        var localizedName: LocalizedStringKey {
            switch self {
            case .off: "跳过"
            case .normal: "正常"
            case .high: "高"
            case .top: "最高"
            }
        }
    }

    let index: String
    let path: String
    let length: Int64
    let completedLength: Int64
    let selected: String
    let uris: [DownloadURI]
    /// aria2-next v3 返回的文件优先级；标准 aria2c 不提供该字段。
    let priority: FilePriority?

    var isSelected: Bool {
        selected.lowercased() == "true"
    }

    func relativePath(baseDir: String) -> String {
        let trimmedBase = baseDir.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let trimmedPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !trimmedBase.isEmpty && trimmedPath.hasPrefix(trimmedBase + "/") {
            let suffix = String(trimmedPath.dropFirst(trimmedBase.count + 1))
            if !suffix.isEmpty {
                return suffix
            }
        }
        let fallback = (path as NSString).lastPathComponent
        return fallback.isEmpty ? path : fallback
    }

    enum CodingKeys: String, CodingKey {
        case index, path, length, completedLength, selected, uris, priority
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        index = try container.decode(String.self, forKey: .index)
        path = try container.decode(String.self, forKey: .path)
        selected = try container.decode(String.self, forKey: .selected)
        uris = try container.decode([DownloadURI].self, forKey: .uris)

        // 宽松解码：不存在的 `priority` 字段与无法识别的取值都视为 nil，保持标准 aria2c 兼容。
        if let rawPriority = try? container.decodeIfPresent(String.self, forKey: .priority) {
            priority = FilePriority(rawValue: rawPriority.lowercased())
        } else {
            priority = nil
        }

        if let lengthStr = try? container.decode(String.self, forKey: .length) {
            length = Int64(lengthStr) ?? 0
        } else {
            length = try container.decode(Int64.self, forKey: .length)
        }

        if let compStr = try? container.decode(String.self, forKey: .completedLength) {
            completedLength = Int64(compStr) ?? 0
        } else {
            completedLength = try container.decode(Int64.self, forKey: .completedLength)
        }
    }
}

struct DownloadURI: Codable, Hashable {
    let uri: String
    let status: String
}

struct BittorrentInfo: Codable, Hashable {
    let announceList: [[String]]?
    let comment: String?
    let creationDate: Int64?
    let mode: String?
    let info: BittorrentDetail?
    // aria2-next 2.4.4+ 在任务状态中提供
    let magnetLink: String?
    // aria2-next v3 在任务状态中提供
    /// 文件选择状态（如 `awaiting` 表示等待用户选择文件）。
    let fileSelectionState: String?
    let infoHashV1: String?
    let infoHashV2: String?
    let state: String?
    /// 是否为私有种子；aria2-next 返回 `"true"` / `"false"` 字符串，这里兼容 Bool。
    let privateTorrent: Bool?

    enum CodingKeys: String, CodingKey {
        case announceList, comment, creationDate, mode, info, magnetLink
        case fileSelectionState, infoHashV1, infoHashV2, state
        case privateTorrent
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        announceList = try? container.decodeIfPresent([[String]].self, forKey: .announceList)
        comment = try? container.decodeIfPresent(String.self, forKey: .comment)
        creationDate = try? container.decodeIfPresent(Int64.self, forKey: .creationDate)
        mode = try? container.decodeIfPresent(String.self, forKey: .mode)
        info = try? container.decodeIfPresent(BittorrentDetail.self, forKey: .info)
        magnetLink = try? container.decodeIfPresent(String.self, forKey: .magnetLink)
        fileSelectionState = try? container.decodeIfPresent(String.self, forKey: .fileSelectionState)
        infoHashV1 = try? container.decodeIfPresent(String.self, forKey: .infoHashV1)
        infoHashV2 = try? container.decodeIfPresent(String.self, forKey: .infoHashV2)
        state = try? container.decodeIfPresent(String.self, forKey: .state)
        privateTorrent = Self.decodeOptionalBool(from: container, forKey: .privateTorrent)
    }

    private static func decodeOptionalBool(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Bool? {
        if let value = try? container.decodeIfPresent(Bool.self, forKey: key) {
            return value
        }
        if let string = try? container.decodeIfPresent(String.self, forKey: key) {
            switch string.lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        if let number = try? container.decodeIfPresent(Int.self, forKey: key) {
            return number != 0
        }
        return nil
    }
}

struct Ed2kInfo: Codable, Hashable {
    // aria2-next 2.4.4+ 在 ED2K 任务状态中提供
    let ed2kLink: String?
}

/// aria2-next 媒体流下载（HLS / DASH）状态。
///
/// aria2 返回的时长、进度、布尔值可能是字符串也可能是数字，因此全部做宽松解码。
struct MediaInfo: Codable, Hashable, Sendable {
    /// 媒体状态（例如 `downloading` / `finished` / `awaiting`）。
    let state: String?
    /// 协议名（例如 `hls` / `dash`），JSON 字段名为 `protocol`。
    let protocolName: String?
    /// 是否为直播（无限时长）流。
    let live: Bool
    /// 总时长（毫秒）。
    let duration: Int64?
    /// 已下载时长（毫秒）。
    let completedDuration: Int64?
    /// 已下载字节数。
    let downloadedLength: Int64
    /// 下载进度 [0.0, 1.0]，未知时为 nil。
    let progress: Double?
    /// 总长度是否已知（直播流通常未知）。
    let lengthKnown: Bool
    let error: String?
    let errorCode: String?

    init(
        state: String? = nil,
        protocolName: String? = nil,
        live: Bool = false,
        duration: Int64? = nil,
        completedDuration: Int64? = nil,
        downloadedLength: Int64 = 0,
        progress: Double? = nil,
        lengthKnown: Bool = false,
        error: String? = nil,
        errorCode: String? = nil
    ) {
        self.state = state
        self.protocolName = protocolName
        self.live = live
        self.duration = duration
        self.completedDuration = completedDuration
        self.downloadedLength = downloadedLength
        self.progress = progress
        self.lengthKnown = lengthKnown
        self.error = error
        self.errorCode = errorCode
    }

    enum CodingKeys: String, CodingKey {
        case state
        case protocolName = "protocol"
        case live
        case duration
        case completedDuration
        case downloadedLength
        case progress
        case lengthKnown
        case error
        case errorCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = Self.decodeOptionalString(from: container, forKey: .state)
        protocolName = Self.decodeOptionalString(from: container, forKey: .protocolName)
        live = Self.decodeBool(from: container, forKey: .live)
        duration = Self.decodeOptionalInt64(from: container, forKey: .duration)
        completedDuration = Self.decodeOptionalInt64(from: container, forKey: .completedDuration)
        downloadedLength = Self.decodeInt64(from: container, forKey: .downloadedLength)
        progress = Self.decodeOptionalDouble(from: container, forKey: .progress)
        lengthKnown = Self.decodeBool(from: container, forKey: .lengthKnown)
        error = Self.decodeOptionalString(from: container, forKey: .error)
        errorCode = Self.decodeOptionalString(from: container, forKey: .errorCode)
    }

    private static func decodeOptionalString(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let value = try? container.decodeIfPresent(String.self, forKey: key) {
            return value
        }
        if let number = try? container.decodeIfPresent(Int64.self, forKey: key) {
            return String(number)
        }
        if let flag = try? container.decodeIfPresent(Bool.self, forKey: key) {
            return flag ? "true" : "false"
        }
        return nil
    }

    private static func decodeInt64(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Int64 {
        decodeOptionalInt64(from: container, forKey: key) ?? 0
    }

    private static func decodeOptionalInt64(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Int64? {
        if let string = try? container.decodeIfPresent(String.self, forKey: key) {
            if let value = Int64(string) { return value }
            if let doubleValue = Double(string) { return Int64(doubleValue) }
            return nil
        }
        if let value = try? container.decodeIfPresent(Int64.self, forKey: key) {
            return value
        }
        if let doubleValue = try? container.decodeIfPresent(Double.self, forKey: key) {
            return Int64(doubleValue)
        }
        return nil
    }

    private static func decodeOptionalDouble(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Double? {
        if let string = try? container.decodeIfPresent(String.self, forKey: key) {
            return Double(string)
        }
        if let value = try? container.decodeIfPresent(Double.self, forKey: key) {
            return value
        }
        if let value = try? container.decodeIfPresent(Int64.self, forKey: key) {
            return Double(value)
        }
        return nil
    }

    private static func decodeBool(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Bool {
        if let value = try? container.decodeIfPresent(Bool.self, forKey: key) {
            return value
        }
        if let string = try? container.decodeIfPresent(String.self, forKey: key) {
            return string.lowercased() == "true" || string == "1"
        }
        if let number = try? container.decodeIfPresent(Int.self, forKey: key) {
            return number != 0
        }
        return false
    }
}

struct BittorrentDetail: Codable, Hashable {
    let name: String?
}
