import SwiftUI

enum PeerSortOrder: String, CaseIterable, Identifiable {
    case downloadSpeed
    case uploadSpeed
    case progress
    case client

    var id: String { rawValue }

    var localizedTitle: LocalizedStringKey {
        switch self {
        case .downloadSpeed: return "下载速度"
        case .uploadSpeed: return "上传速度"
        case .progress: return "拥有进度"
        case .client: return "客户端"
        }
    }
}

struct InspectorPeersTab: View {
    let task: DownloadTask
    let peers: [PeerInfo]
    let isLoading: Bool

    @State private var sortOrder: PeerSortOrder = .downloadSpeed

    private var seederCount: Int {
        peers.reduce(into: 0) { count, peer in
            if peer.seeder { count += 1 }
        }
    }

    private var sortedPeers: [PeerInfo] {
        peers.sorted { lhs, rhs in
            switch sortOrder {
            case .downloadSpeed:
                if lhs.downloadSpeed != rhs.downloadSpeed {
                    return lhs.downloadSpeed > rhs.downloadSpeed
                }
                return lhs.uploadSpeed > rhs.uploadSpeed
            case .uploadSpeed:
                if lhs.uploadSpeed != rhs.uploadSpeed {
                    return lhs.uploadSpeed > rhs.uploadSpeed
                }
                return lhs.downloadSpeed > rhs.downloadSpeed
            case .progress:
                let lp = BitfieldUtil.peerCompletionFraction(
                    peerBitfield: lhs.bitfield,
                    numPieces: task.numPieces,
                    seeder: lhs.seeder
                )
                let rp = BitfieldUtil.peerCompletionFraction(
                    peerBitfield: rhs.bitfield,
                    numPieces: task.numPieces,
                    seeder: rhs.seeder
                )
                if lp != rp { return lp > rp }
                return lhs.downloadSpeed > rhs.downloadSpeed
            case .client:
                let lc = lhs.parsedClientName ?? ""
                let rc = rhs.parsedClientName ?? ""
                if lc != rc { return lc.localizedCaseInsensitiveCompare(rc) == .orderedAscending }
                return lhs.endpoint < rhs.endpoint
            }
        }
    }

    var body: some View {
        if task.status != .active {
            InspectorEmptyNoticeCard(
                systemImage: "person.2.slash",
                title: "任务未活跃",
                description: "仅下载中或做种中的 BT 任务可查看实时连接的客户端。"
            )
        } else if isLoading && peers.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在获取已连接客户端…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 32)
        } else if peers.isEmpty {
            InspectorEmptyNoticeCard(
                systemImage: "antenna.radiowaves.left.and.right",
                title: "暂无已连接客户端",
                description: "正在等待 Tracker、DHT 或 PEX 发现可用节点。"
            )
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(
                        String(
                            format: String(localized: "共 %lld 个节点 · %lld 个做种"),
                            Int64(peers.count),
                            Int64(seederCount)
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                    Spacer(minLength: 4)

                    Menu {
                        ForEach(PeerSortOrder.allCases) { order in
                            Button {
                                sortOrder = order
                            } label: {
                                if sortOrder == order {
                                    Label(order.localizedTitle, systemImage: "checkmark")
                                } else {
                                    Text(order.localizedTitle)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text(sortOrder.localizedTitle)
                        }
                        .font(.caption)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                VStack(spacing: 0) {
                    ForEach(sortedPeers) { peer in
                        InspectorPeerRow(peer: peer, numPieces: task.numPieces)

                        if peer.id != sortedPeers.last?.id {
                            Divider()
                                .padding(.vertical, 8)
                        }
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
    }
}

private struct InspectorPeerRow: View {
    let peer: PeerInfo
    let numPieces: Int?

    private var progressFraction: Double {
        BitfieldUtil.peerCompletionFraction(
            peerBitfield: peer.bitfield,
            numPieces: numPieces,
            seeder: peer.seeder
        )
    }

    private var clientDisplayName: String {
        peer.parsedClientName ?? String(localized: "未知客户端")
    }

    private var isBothChoked: Bool {
        peer.amChoking && peer.peerChoking && peer.downloadSpeed == 0 && peer.uploadSpeed == 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 6) {
                Text(clientDisplayName)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                if peer.seeder {
                    InspectorTagPill(text: String(localized: "做种"), tint: .green)
                } else if isBothChoked {
                    InspectorTagPill(text: String(localized: "阻塞"), tint: .secondary)
                        .help(String(localized: "双方均处于阻塞状态，暂未传输数据"))
                }

                Text("\(Int((progressFraction * 100).rounded()))%")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(peer.endpoint)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    if peer.downloadSpeed > 0 {
                        Label(
                            "\(ByteCountFormatterUtil.string(fromByteCount: peer.downloadSpeed))/s",
                            systemImage: "arrow.down"
                        )
                        .foregroundStyle(.primary)
                    }
                    if peer.uploadSpeed > 0 {
                        Label(
                            "\(ByteCountFormatterUtil.string(fromByteCount: peer.uploadSpeed))/s",
                            systemImage: "arrow.up"
                        )
                        .foregroundStyle(.green)
                    }
                    if peer.downloadSpeed == 0 && peer.uploadSpeed == 0 {
                        Text("空闲")
                            .foregroundStyle(.tertiary)
                    }
                }
                .font(.caption2)
                .monospacedDigit()
            }

            TaskProgressBar(
                progress: progressFraction,
                tint: peer.seeder ? .green : .accentColor,
                height: 3
            )
        }
        .contextMenu {
            Button("复制节点地址") {
                TaskFinderService.copyToClipboard(peer.endpoint)
            }
            if !peer.peerId.isEmpty {
                Button("复制 Peer ID") {
                    TaskFinderService.copyToClipboard(peer.peerId)
                }
            }
        }
    }
}

struct InspectorServersTab: View {
    let task: DownloadTask
    let servers: [ServerConnectionInfo]
    let isLoading: Bool

    var body: some View {
        if task.status != .active {
            InspectorEmptyNoticeCard(
                systemImage: "network.slash",
                title: "任务未活跃",
                description: "仅正在下载的任务可查看活跃服务器连接。"
            )
        } else if isLoading && servers.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在获取连接信息…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 32)
        } else if servers.isEmpty {
            InspectorEmptyNoticeCard(
                systemImage: "server.rack",
                title: "暂无活跃连接",
                description: "当前没有已建立的服务器数据连接。"
            )
        } else {
            let title = String(format: String(localized: "活跃服务器 (%lld)"), Int64(servers.count))
            InspectorSectionCard(rawTitle: title) {
                VStack(spacing: 0) {
                    ForEach(servers) { server in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(server.hostLabel)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Spacer(minLength: 4)

                                Text("\(ByteCountFormatterUtil.string(fromByteCount: server.downloadSpeed))/s")
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .monospacedDigit()
                            }

                            Text(server.displayURL)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                        .contextMenu {
                            Button("复制链接") {
                                TaskFinderService.copyToClipboard(server.displayURL)
                            }
                        }

                        if server.id != servers.last?.id {
                            Divider()
                                .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
    }
}

struct InspectorEmptyNoticeCard: View {
    let systemImage: String
    let title: LocalizedStringKey
    let description: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)

            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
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
