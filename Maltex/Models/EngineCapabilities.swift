import Foundation

/// `aria2.getVersion` RPC 的原始响应模型。
///
/// `product`、`mediaFeatures`、`downloadFeatures` 仅 aria2-next 提供，
/// 因此全部声明为可选，保证连接标准 `aria2c` 时也能成功解码。
struct EngineVersionResponse: Decodable, Sendable {
    let version: String
    let product: String?
    let rpcVersion: String?
    let enabledFeatures: [String]?
    let mediaFeatures: [String]?
    let downloadFeatures: [String]?
}

/// 当前连接内核的能力快照。
///
/// 严格隔离边界：所有扩展能力（ED2K、HLS/DASH、BT 扩展操作、单 GID 磁力选文件等）
/// 都由本类型的计算属性判定，调用方不得再用二进制来源或版本号自行猜测，
/// 避免切回标准 `aria2c` 时触发不支持的操作。
struct EngineCapabilities: Equatable, Sendable {
    let version: String
    let product: String?
    let enabledFeatures: [String]
    let mediaFeatures: [String]
    let downloadFeatures: [String]
    /// 是否来自真实 RPC 握手（`aria2.getVersion` 成功返回）。
    let isVerified: Bool

    init(
        version: String,
        product: String?,
        enabledFeatures: [String],
        mediaFeatures: [String],
        downloadFeatures: [String],
        isVerified: Bool
    ) {
        self.version = version
        self.product = product
        self.enabledFeatures = enabledFeatures
        self.mediaFeatures = mediaFeatures
        self.downloadFeatures = downloadFeatures
        self.isVerified = isVerified
    }

    /// 未连接 RPC 时的标准 `aria2c` 预判值。
    static let standardFallback = EngineCapabilities(
        version: "",
        product: nil,
        enabledFeatures: [],
        mediaFeatures: [],
        downloadFeatures: [],
        isVerified: false
    )

    /// 连接建立前按二进制来源做的保守预判：仅 `.bundledAria2Next` 预判为 aria2-next。
    static func fallback(for source: SettingsStore.Aria2BinarySource) -> EngineCapabilities {
        guard source == .bundledAria2Next else {
            return .standardFallback
        }
        return EngineCapabilities(
            version: "",
            product: "aria2-next",
            enabledFeatures: [],
            mediaFeatures: [],
            downloadFeatures: [],
            isVerified: false
        )
    }

    init(from response: EngineVersionResponse) {
        self.init(
            version: response.version,
            product: response.product,
            enabledFeatures: response.enabledFeatures ?? [],
            mediaFeatures: response.mediaFeatures ?? [],
            downloadFeatures: response.downloadFeatures ?? [],
            isVerified: true
        )
    }

    // MARK: - 内核识别

    /// 是否为 aria2-next 内核（含 v2.x 的 `Aria2 Next` 与 v3.x 的 `aria2-next`）。
    var isAria2Next: Bool {
        if product?.lowercased() == "aria2-next" {
            return true
        }
        return enabledFeatures.contains {
            $0.caseInsensitiveCompare("ED2K") == .orderedSame
                || $0.caseInsensitiveCompare("HLS/DASH") == .orderedSame
        }
    }

    /// 是否为 aria2-next v3（产品标识为 `aria2-next` 的版本线）。
    var isAria2NextV3: Bool {
        product?.lowercased() == "aria2-next"
    }

    // MARK: - 能力开关

    /// 实验性链接协议（ED2K 等）。
    var supportsExperimentalLinks: Bool {
        isAria2Next
    }

    /// 支持小数限速（如 `1.5M`、`0.5G`）。
    var supportsDecimalSpeedLimit: Bool {
        isAria2Next
    }

    /// 统计并发时排除仅做种任务（`--detach-share-only`）。
    var supportsDetachShareOnly: Bool {
        isAria2Next
    }

    /// 磁力链接以单 GID 形式提供文件选择（`pause-metadata` + `fileSelectionState`）。
    var supportsSingleGIDMagnetSelection: Bool {
        isAria2NextV3
    }

    /// 支持 `aria2.moveDownload` 移动已完成/进行中的下载目录。
    var supportsMoveDownload: Bool {
        isAria2NextV3
    }

    /// 支持 BT 扩展操作（强制汇报、强制校验、文件优先级）。
    var supportsBtExtendedActions: Bool {
        isAria2NextV3
    }

    /// 支持媒体流下载（HLS/DASH）。
    var supportsMediaDownloads: Bool {
        guard isAria2Next else { return false }
        if !mediaFeatures.isEmpty {
            return true
        }
        return enabledFeatures.contains { $0.caseInsensitiveCompare("HLS/DASH") == .orderedSame }
    }

    /// 面向用户的内核展示名，例如 `aria2-next 3.1.5` / `aria2 1.37.0`。
    var displayName: String {
        let base = isAria2Next ? "aria2-next" : "aria2"
        guard !version.isEmpty else { return base }
        return "\(base) \(version)"
    }
}
