import SwiftUI

struct TaskInspectorView: View {
    let selectedTasks: [DownloadTask]
    let onResume: (Set<String>) -> Void
    let onPause: (Set<String>) -> Void
    let onDelete: (Set<String>) -> Void
    var onFetchPeers: (String) async -> [PeerInfo] = { _ in [] }
    var onFetchServers: (String) async -> [ServerConnectionInfo] = { _ in [] }
    var onFetchOptions: (String) async -> [String: String] = { _ in [:] }
    var onUpdateSelectedFiles: (String, Set<String>) async -> Bool = { _, _ in false }

    var body: some View {
        Group {
            if selectedTasks.count == 1, let task = selectedTasks.first {
                SingleTaskInspectorContent(
                    task: task,
                    onResume: { onResume([task.gid]) },
                    onPause: { onPause([task.gid]) },
                    onFetchPeers: onFetchPeers,
                    onFetchServers: onFetchServers,
                    onFetchOptions: onFetchOptions,
                    onUpdateSelectedFiles: onUpdateSelectedFiles
                )
            } else if selectedTasks.count > 1 {
                MultiTaskInspectorContent(
                    tasks: selectedTasks,
                    onResume: onResume,
                    onPause: onPause,
                    onDelete: onDelete
                )
            } else {
                ContentUnavailableView(
                    "未选择任务",
                    systemImage: "sidebar.right",
                    description: Text("在列表中选择一个下载任务以查看详情。")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum InspectorTab: String, CaseIterable, Identifiable {
    case overview
    case connections
    case files

    var id: String { rawValue }

    func localizedTitle(isBitTorrent: Bool) -> LocalizedStringKey {
        switch self {
        case .overview:
            return "概览"
        case .connections:
            return isBitTorrent ? "客户端" : "连接"
        case .files:
            return "文件"
        }
    }
}

private struct SingleTaskInspectorContent: View {
    @Environment(\.colorScheme) private var colorScheme

    let task: DownloadTask
    let onResume: () -> Void
    let onPause: () -> Void
    let onFetchPeers: (String) async -> [PeerInfo]
    let onFetchServers: (String) async -> [ServerConnectionInfo]
    let onFetchOptions: (String) async -> [String: String]
    let onUpdateSelectedFiles: (String, Set<String>) async -> Bool

    @State private var selectedTab: InspectorTab = .overview
    @State private var peers: [PeerInfo] = []
    @State private var servers: [ServerConnectionInfo] = []
    @State private var isLoadingConnections = false
    @State private var runtimeTrackerOption: String?
    @State private var isTrackerExpanded = false
    @State private var copiedToken: String?

    private var revealURL: URL? {
        task.revealURL()
    }

    private var primaryLink: String? {
        task.downloadURLs.first ?? task.shareLink
    }

    private var trackerGroups: [TrackerTierGroup] {
        TrackerURLFormatter.mergedTrackers(
            announceList: task.bittorrent?.announceList,
            runtimeOptionTracker: runtimeTrackerOption
        )
    }

    private var totalTrackerCount: Int {
        trackerGroups.reduce(0) { $0 + $1.urls.count }
    }

    private var peerPollKey: String {
        "\(task.gid)|\(selectedTab.rawValue)|\(task.status.rawValue)|\(task.isBitTorrent)"
    }

    private var optionLoadKey: String {
        "\(task.gid)|\(task.status.rawValue)|\(task.isBitTorrent)"
    }

    var body: some View {
        VStack(spacing: 0) {
            pinnedHeader
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .overview:
                        overviewTabContent
                    case .connections:
                        if task.isBitTorrent {
                            InspectorPeersTab(
                                task: task,
                                peers: peers,
                                isLoading: isLoadingConnections
                            )
                        } else {
                            InspectorServersTab(
                                task: task,
                                servers: servers,
                                isLoading: isLoadingConnections
                            )
                        }
                    case .files:
                        InspectorFilesTab(
                            task: task,
                            onUpdateSelectedFiles: onUpdateSelectedFiles
                        )
                    }
                }
                .padding(16)
            }
            .maltexSoftScrollEdgeEffect(for: .top)
        }
        .onChange(of: task.gid) {
            peers = []
            servers = []
            runtimeTrackerOption = nil
            isLoadingConnections = false
            copiedToken = nil
            let initialCount = task.trackerTiers.reduce(0) { $0 + $1.count }
            isTrackerExpanded = initialCount > 0 && initialCount <= 5
        }
        .onAppear {
            let initialCount = task.trackerTiers.reduce(0) { $0 + $1.count }
            isTrackerExpanded = initialCount > 0 && initialCount <= 5
        }
        .task(id: peerPollKey) {
            await pollConnectionsLoop()
        }
        .task(id: optionLoadKey) {
            await loadTaskOptionsIfNeeded()
        }
    }

    private var pinnedHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                TaskTypeBadge(
                    systemImage: task.statusIconName,
                    fillColor: task.statusColor.opacity(colorScheme == .dark ? 0.22 : 0.12),
                    iconColor: task.statusColor,
                    size: 38,
                    cornerRadius: 9,
                    iconFontSize: 17
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        TaskStatusPill(
                            title: task.localizedDisplayStatusName,
                            tint: task.statusColor
                        )

                        if let proto = task.protocolBadgeText {
                            InspectorTagPill(text: proto, tint: .secondary)
                        }

                        Text(task.gid)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(task.progressPercentageText)
                        .font(.system(.callout, weight: .semibold))
                        .monospacedDigit()

                    Text(
                        "\(ByteCountFormatterUtil.string(fromByteCount: task.completedLength)) / \(ByteCountFormatterUtil.string(fromByteCount: task.totalLength))"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)

                    Spacer(minLength: 4)

                    if task.status == .active {
                        HStack(spacing: 6) {
                            if task.downloadSpeed > 0 {
                                Label(
                                    "\(ByteCountFormatterUtil.string(fromByteCount: task.downloadSpeed))/s",
                                    systemImage: "arrow.down"
                                )
                                .foregroundStyle(.primary)
                            }
                            if task.uploadSpeed > 0 {
                                Label(
                                    "\(ByteCountFormatterUtil.string(fromByteCount: task.uploadSpeed))/s",
                                    systemImage: "arrow.up"
                                )
                                .foregroundStyle(.green)
                            }
                        }
                        .font(.caption2)
                        .monospacedDigit()
                        .labelStyle(.titleAndIcon)
                    }
                }

                TaskProgressBar(
                    progress: task.progressFraction,
                    tint: task.statusColor,
                    height: 5
                )
            }

            actionStrip

            Picker("", selection: $selectedTab) {
                ForEach(InspectorTab.allCases) { tab in
                    Text(tab.localizedTitle(isBitTorrent: task.isBitTorrent))
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var actionStrip: some View {
        GlassGroupContainer(spacing: 8) {
            actionStripButtons
        }
    }

    private var actionStripButtons: some View {
        HStack(spacing: 8) {
            if !task.isDownloadComplete {
                Button(action: task.status == .active ? onPause : onResume) {
                    Label(
                        task.status == .active
                            ? String(localized: "暂停")
                            : String(localized: "开始"),
                        systemImage: task.status == .active ? "pause.fill" : "play.fill"
                    )
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
                }
                .maltexGlassButtonStyle(prominent: false)
                .controlSize(.small)
            }

            if let url = revealURL {
                Button {
                    TaskFinderService.reveal(url: url)
                } label: {
                    Label(String(localized: "访达"), systemImage: "folder")
                        .labelStyle(.titleAndIcon)
                        .frame(maxWidth: .infinity)
                }
                .maltexGlassButtonStyle(prominent: false)
                .controlSize(.small)
                .help(String(localized: "在 Finder 中显示"))
            }

            if let link = primaryLink {
                Button {
                    copyWithFeedback(link, token: "primaryLink")
                } label: {
                    Label(
                        copiedToken == "primaryLink"
                            ? String(localized: "已复制")
                            : String(localized: "复制链接"),
                        systemImage: copiedToken == "primaryLink" ? "checkmark" : "link"
                    )
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
                }
                .maltexGlassButtonStyle(prominent: false)
                .controlSize(.small)
            }
        }
    }

    @ViewBuilder
    private var overviewTabContent: some View {
        transferStatsCard

        if let numPieces = task.numPieces, numPieces > 0 {
            piecesCard(numPieces: numPieces)
        }

        if task.isBitTorrent {
            bittorrentMetadataCard
            trackersDisclosureCard
        } else if !task.downloadURLs.isEmpty || !(task.ed2k?.ed2kLink ?? "").isEmpty {
            directSourceCard
        }
    }

    private var transferStatsCard: some View {
        InspectorSectionCard(title: "传输概览") {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                InspectorKeyValueRow(label: "状态", value: task.localizedDisplayStatusName)

                if let verified = task.verifiedLength, task.totalLength > 0,
                   verified > 0 || task.verifyIntegrityPending {
                    let pct = Int((min(max(Double(verified) / Double(task.totalLength), 0), 1) * 100).rounded())
                    InspectorKeyValueRow(
                        label: "校验进度",
                        value: "\(ByteCountFormatterUtil.string(fromByteCount: verified)) (\(pct)%)"
                    )
                }

                if let errorDesc = task.localizedErrorDescription {
                    InspectorKeyValueRow(
                        label: "错误原因",
                        value: errorDesc,
                        valueColor: .red
                    )
                }

                InspectorKeyValueRow(
                    label: "下载网速",
                    value: "\(ByteCountFormatterUtil.string(fromByteCount: task.downloadSpeed))/s"
                )

                InspectorKeyValueRow(
                    label: "上传网速",
                    value: "\(ByteCountFormatterUtil.string(fromByteCount: task.uploadSpeed))/s"
                )

                if task.status == .active && !task.isSeeding {
                    InspectorKeyValueRow(
                        label: "剩余时间",
                        value: task.remainingSeconds.map {
                            DurationFormatterUtil.string(fromSeconds: $0)
                        } ?? String(localized: "计算中")
                    )
                }

                if task.isBitTorrent || task.uploadLength > 0 {
                    InspectorKeyValueRow(
                        label: "已上传",
                        value: ByteCountFormatterUtil.string(fromByteCount: task.uploadLength)
                    )

                    if let ratio = task.shareRatio {
                        InspectorKeyValueRow(
                            label: "分享率",
                            value: String(format: "%.2f", ratio)
                        )
                    }
                }

                InspectorKeyValueRow(label: "连接数", value: "\(task.connections)")

                if let seeders = task.numSeeders {
                    InspectorKeyValueRow(label: "做种数", value: "\(seeders)")
                }

                if let addedDate = task.addedDate {
                    InspectorKeyValueRow(
                        label: "添加时间",
                        value: DateTimeFormatterUtil.string(from: addedDate)
                    )
                }

                if let completedDate = task.completedDate {
                    InspectorKeyValueRow(
                        label: "完成时间",
                        value: DateTimeFormatterUtil.string(from: completedDate)
                    )
                }

                if !task.dir.isEmpty {
                    GridRow(alignment: .firstTextBaseline) {
                        Text("保存位置")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.leading)

                        if let dirURL = revealURL {
                            Button {
                                TaskFinderService.reveal(url: dirURL)
                            } label: {
                                Text(task.dir)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                    .multilineTextAlignment(.leading)
                            }
                            .buttonStyle(.link)
                        } else {
                            Text(task.dir)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                    }
                    .font(.callout)
                }
            }
        }
    }

    private func piecesCard(numPieces: Int) -> some View {
        let completedPieces = task.isDownloadComplete
            ? numPieces
            : BitfieldUtil.completedPieceCount(bitfield: task.bitfield, numPieces: numPieces)
        let ratios: [Double] = task.isDownloadComplete
            ? Array(repeating: 1.0, count: 60)
            : BitfieldUtil.sampledFillRatios(bitfield: task.bitfield, numPieces: numPieces, bucketCount: 60)

        return InspectorSectionCard(title: "分块信息") {
            VStack(alignment: .leading, spacing: 8) {
                PieceBitfieldBar(ratios: ratios, tint: task.statusColor)

                HStack {
                    Text(
                        String(
                            format: String(localized: "已完成 %lld / %lld 块"),
                            Int64(completedPieces),
                            Int64(numPieces)
                        )
                    )
                    Spacer()
                    if let pieceLength = task.pieceLength, pieceLength > 0 {
                        Text(
                            String(
                                format: String(localized: "单块 %@"),
                                ByteCountFormatterUtil.string(fromByteCount: pieceLength)
                            )
                        )
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
        }
    }

    private var bittorrentMetadataCard: some View {
        InspectorSectionCard(title: "BT 信息") {
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                if let infoHash = task.infoHash, !infoHash.isEmpty {
                    GridRow(alignment: .firstTextBaseline) {
                        Text("Info Hash")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.leading)

                        HStack(spacing: 6) {
                            Text(infoHash)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)

                            Spacer(minLength: 4)

                            Button {
                                copyWithFeedback(infoHash, token: "infoHash")
                            } label: {
                                Image(systemName: copiedToken == "infoHash" ? "checkmark" : "doc.on.doc")
                                    .font(.caption)
                                    .foregroundStyle(copiedToken == "infoHash" ? .green : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help(String(localized: "复制 Info Hash"))
                        }
                    }
                    .font(.callout)
                }

                if let mode = task.bittorrent?.mode, !mode.isEmpty {
                    InspectorKeyValueRow(
                        label: "种子模式",
                        value: localizedTorrentMode(mode)
                    )
                }

                if let creationTimestamp = task.bittorrent?.creationDate, creationTimestamp > 0 {
                    InspectorKeyValueRow(
                        label: "创建时间",
                        value: DateTimeFormatterUtil.string(
                            from: Date(timeIntervalSince1970: TimeInterval(creationTimestamp))
                        )
                    )
                }

                if let comment = task.bittorrent?.comment?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !comment.isEmpty {
                    GridRow(alignment: .top) {
                        Text("种子备注")
                            .foregroundStyle(.secondary)
                            .gridColumnAlignment(.leading)

                        Text(comment)
                            .foregroundStyle(.primary)
                            .font(.caption)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
            }
        }
    }

    private var trackersDisclosureCard: some View {
        let title = String(format: String(localized: "Tracker (%lld)"), Int64(totalTrackerCount))
        let allURLs = trackerGroups.flatMap(\.urls)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                if !allURLs.isEmpty {
                    Button {
                        copyWithFeedback(allURLs.joined(separator: "\n"), token: "allTrackers")
                    } label: {
                        Label(
                            copiedToken == "allTrackers"
                                ? String(localized: "已复制")
                                : String(localized: "复制全部"),
                            systemImage: copiedToken == "allTrackers" ? "checkmark" : "doc.on.doc"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(copiedToken == "allTrackers" ? .green : .accentColor)
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                DisclosureGroup(isExpanded: $isTrackerExpanded) {
                    if trackerGroups.isEmpty {
                        Text("无 Tracker，当前仅通过 DHT / PEX 发现节点")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(trackerGroups) { group in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(groupHeaderLabel(group))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.secondary)

                                    ForEach(group.urls, id: \.self) { url in
                                        HStack(spacing: 6) {
                                            InspectorTagPill(
                                                text: TrackerURLFormatter.protocolTag(for: url),
                                                tint: .accentColor
                                            )

                                            Text(url)
                                                .font(.system(.caption2, design: .monospaced))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                                .textSelection(.enabled)

                                            Spacer(minLength: 4)

                                            Button {
                                                copyWithFeedback(url, token: "tracker:\(url)")
                                            } label: {
                                                Image(
                                                    systemName: copiedToken == "tracker:\(url)"
                                                        ? "checkmark"
                                                        : "doc.on.doc"
                                                )
                                                .font(.caption2)
                                                .foregroundStyle(
                                                    copiedToken == "tracker:\(url)" ? .green : .secondary
                                                )
                                            }
                                            .buttonStyle(.plain)
                                            .help(String(localized: "复制 Tracker 地址"))
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                } label: {
                    Text(
                        totalTrackerCount == 0
                            ? String(localized: "无 Tracker")
                            : (isTrackerExpanded
                                ? String(localized: "收起列表")
                                : String(localized: "展开查看全部 Tracker"))
                    )
                    .font(.callout)
                    .foregroundStyle(.primary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 0.5)
            )
        }
    }

    private var directSourceCard: some View {
        let urls: [String] = {
            if !task.downloadURLs.isEmpty {
                return task.downloadURLs
            }
            if let ed2kLink = task.ed2k?.ed2kLink, !ed2kLink.isEmpty {
                return [ed2kLink]
            }
            return []
        }()

        return InspectorSectionCard(title: "下载来源") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(urls, id: \.self) { url in
                    HStack(spacing: 6) {
                        Text(url)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .textSelection(.enabled)

                        Spacer(minLength: 4)

                        Button {
                            copyWithFeedback(url, token: "src:\(url)")
                        } label: {
                            Image(systemName: copiedToken == "src:\(url)" ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                                .foregroundStyle(copiedToken == "src:\(url)" ? .green : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(String(localized: "复制链接"))
                    }
                    if url != urls.last {
                        Divider()
                    }
                }
            }
        }
    }

    private func groupHeaderLabel(_ group: TrackerTierGroup) -> String {
        if group.isRuntime {
            return String(localized: "运行期追加")
        }
        if let tier = group.tierNumber {
            return String(format: String(localized: "层级 %lld"), Int64(tier))
        }
        return String(localized: "种子内置")
    }

    private func localizedTorrentMode(_ mode: String) -> String {
        switch mode.lowercased() {
        case "single":
            return String(localized: "单文件")
        case "multi":
            return String(localized: "多文件")
        default:
            return mode
        }
    }

    private func copyWithFeedback(_ text: String, token: String) {
        TaskFinderService.copyToClipboard(text)
        copiedToken = token
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if copiedToken == token {
                copiedToken = nil
            }
        }
    }

    private func pollConnectionsLoop() async {
        guard selectedTab == .connections, task.status == .active else {
            peers = []
            servers = []
            isLoadingConnections = false
            return
        }

        isLoadingConnections = true
        while !Task.isCancelled {
            if task.isBitTorrent {
                let fetched = await onFetchPeers(task.gid)
                if Task.isCancelled { break }
                peers = fetched
            } else {
                let fetched = await onFetchServers(task.gid)
                if Task.isCancelled { break }
                servers = fetched
            }
            isLoadingConnections = false
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    private func loadTaskOptionsIfNeeded() async {
        guard task.isBitTorrent,
              task.status == .active || task.status == .waiting || task.status == .paused
        else {
            runtimeTrackerOption = nil
            return
        }
        let options = await onFetchOptions(task.gid)
        guard !Task.isCancelled else { return }
        let btTracker = options["bt-tracker"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        runtimeTrackerOption = (btTracker?.isEmpty == false) ? btTracker : nil
    }
}

private struct PieceBitfieldBar: View {
    @Environment(\.colorScheme) private var colorScheme

    let ratios: [Double]
    let tint: Color

    var body: some View {
        let trackColor = Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08)

        HStack(spacing: 1) {
            ForEach(Array(ratios.enumerated()), id: \.offset) { _, ratio in
                let clamped = min(max(ratio, 0.0), 1.0)
                Rectangle()
                    .fill(clamped > 0 ? tint.opacity(0.28 + clamped * 0.72) : trackColor)
            }
        }
        .frame(height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

private struct MultiTaskInspectorContent: View {
    @Environment(\.colorScheme) private var colorScheme

    let tasks: [DownloadTask]
    let onResume: (Set<String>) -> Void
    let onPause: (Set<String>) -> Void
    let onDelete: (Set<String>) -> Void

    private var gids: Set<String> {
        Set(tasks.map(\.gid))
    }

    private var totalLength: Int64 {
        tasks.reduce(0) { $0 + $1.totalLength }
    }

    private var completedLength: Int64 {
        tasks.reduce(0) { $0 + $1.completedLength }
    }

    private var totalUploadLength: Int64 {
        tasks.reduce(0) { $0 + $1.uploadLength }
    }

    private var totalDownloadSpeed: Int64 {
        tasks.reduce(0) { $0 + $1.downloadSpeed }
    }

    private var totalUploadSpeed: Int64 {
        tasks.reduce(0) { $0 + $1.uploadSpeed }
    }

    private var overallProgressFraction: Double {
        guard totalLength > 0 else { return 0 }
        return min(max(Double(completedLength) / Double(totalLength), 0), 1)
    }

    private var canResumeAny: Bool {
        tasks.contains { $0.status == .paused || $0.status == .error || $0.status == .waiting }
    }

    private var canPauseAny: Bool {
        tasks.contains { $0.status == .active || $0.status == .waiting }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    TaskTypeBadge(
                        systemImage: "square.stack.3d.up.fill",
                        fillColor: Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12),
                        iconColor: .accentColor,
                        size: 40,
                        cornerRadius: 10,
                        iconFontSize: 18
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(format: String(localized: "已选择 %lld 个任务"), Int64(tasks.count)))
                            .font(.headline)

                        Text("批量查看统计并执行操作")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                InspectorSectionCard(title: "选中汇总") {
                    VStack(alignment: .leading, spacing: 10) {
                        TaskProgressBar(
                            progress: overallProgressFraction,
                            tint: .accentColor,
                            height: 5
                        )

                        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                            InspectorKeyValueRow(
                                label: "总大小",
                                value: ByteCountFormatterUtil.string(fromByteCount: totalLength)
                            )
                            InspectorKeyValueRow(
                                label: "已完成",
                                value: ByteCountFormatterUtil.string(fromByteCount: completedLength)
                            )
                            if totalUploadLength > 0 {
                                InspectorKeyValueRow(
                                    label: "已上传",
                                    value: ByteCountFormatterUtil.string(fromByteCount: totalUploadLength)
                                )
                            }
                            InspectorKeyValueRow(
                                label: "下载网速",
                                value: "\(ByteCountFormatterUtil.string(fromByteCount: totalDownloadSpeed))/s"
                            )
                            InspectorKeyValueRow(
                                label: "上传网速",
                                value: "\(ByteCountFormatterUtil.string(fromByteCount: totalUploadSpeed))/s"
                            )
                        }
                    }
                }

                GlassGroupContainer(spacing: 8) {
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                onResume(gids)
                            } label: {
                                Label(String(localized: "全部开始"), systemImage: "play.fill")
                                    .labelStyle(.titleAndIcon)
                                    .frame(maxWidth: .infinity)
                            }
                            .maltexGlassButtonStyle(prominent: false)
                            .disabled(!canResumeAny)

                            Button {
                                onPause(gids)
                            } label: {
                                Label(String(localized: "全部暂停"), systemImage: "pause.fill")
                                    .labelStyle(.titleAndIcon)
                                    .frame(maxWidth: .infinity)
                            }
                            .maltexGlassButtonStyle(prominent: false)
                            .disabled(!canPauseAny)
                        }

                        Button(role: .destructive) {
                            onDelete(gids)
                        } label: {
                            Label(String(localized: "删除选中任务"), systemImage: "trash")
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity)
                        }
                        .maltexGlassButtonStyle(prominent: false)
                    }
                }
            }
            .padding(16)
        }
        .maltexSoftScrollEdgeEffect(for: .top)
    }
}

struct InspectorSectionCard<Content: View>: View {
    private let titleText: Text
    @ViewBuilder private let content: Content

    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.titleText = Text(title)
        self.content = content()
    }

    init(rawTitle: String, @ViewBuilder content: () -> Content) {
        self.titleText = Text(rawTitle)
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            titleText
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            content
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 0.5)
                )
        }
    }
}

struct InspectorKeyValueRow: View {
    let label: LocalizedStringKey
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.leading)

            Text(value)
                .foregroundStyle(valueColor)
                .fontWeight(.medium)
                .monospacedDigit()
                .textSelection(.enabled)
        }
        .font(.callout)
    }
}

struct InspectorTagPill: View {
    @Environment(\.colorScheme) private var colorScheme

    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(
                Capsule().fill(tint.opacity(colorScheme == .dark ? 0.22 : 0.12))
            )
            .fixedSize()
    }
}
