import SwiftUI

struct BitTorrentSettingsPane: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var taskStore: TaskStore
    @State private var trackerService = TrackerService()
    @State private var customSourceInput = ""
    @State private var showSyncAlert = false
    @State private var syncAlertTitle = ""
    @State private var syncAlertMessage = ""
    @State private var showRestartPrompt = false
    @State private var trackerEntries: [TrackerEntry] = []
    @State private var showProbePanel = false
    @State private var isSourcePickerExpanded = false

    private var trackerCount: Int {
        settings.trackerServers
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .count
    }

    private var lastSyncText: String {
        guard let date = settings.lastTrackerSyncDate else {
            return String(localized: "从未同步")
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return String(localized: "上次同步: \(formatter.string(from: date))")
    }

    private var isAria2NextSelected: Bool {
        SettingsEngineContext.isAria2NextSelected(settings: settings, taskStore: taskStore)
    }

    var body: some View {
        Form {
            Section("Tracker 管理") {
                HStack(spacing: 10) {
                    Button {
                        Task { await syncTrackers() }
                    } label: {
                        HStack(spacing: 6) {
                            if trackerService.isSyncing {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text("同步 Tracker")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(trackerService.isSyncing || settings.selectedTrackerSourceURLs.isEmpty)

                    Text(lastSyncText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("已选 \(settings.selectedTrackerSourceURLs.count) 个源")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                DisclosureGroup("选择 Tracker 源", isExpanded: $isSourcePickerExpanded) {
                    TrackerSourcePickerContent(
                        selectedURLs: settings.selectedTrackerSourceURLs,
                        customURLs: settings.customTrackerSourceURLs,
                        customSourceInput: $customSourceInput,
                        onToggle: toggleSource,
                        onAddCustom: addCustomSource,
                        onRemoveCustom: removeCustomSource
                    )
                    .padding(.top, 8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    TextEditor(text: $settings.trackerServers)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 108)
                        .padding(4)
                        .background(Color(nsColor: .textBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                        )

                    HStack {
                        Text("每行输入一个 Tracker 地址")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("共 \(trackerCount) 个 Tracker")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    probeControlsRow
                    if showProbePanel && !trackerEntries.isEmpty {
                        TrackerProbeTableView(entries: trackerEntries)
                    }
                }
            }

            Section("端口与行为") {
                SettingsNumberRow(
                    "BT 监听端口",
                    subtitle: isAria2NextSelected ? "同时用于 DHT 与 uTP" : nil,
                    value: $settings.btPort,
                    fieldWidth: 80
                )

                if !isAria2NextSelected {
                    SettingsNumberRow("DHT 监听端口", value: $settings.dhtPort, fieldWidth: 80)
                }

                Toggle("启动时自动同步 Tracker", isOn: $settings.autoSyncTracker)
                Toggle("自动开始下载磁力链接", isOn: $settings.btAutoStart)

                if !isAria2NextSelected {
                    Toggle("保存磁力链接元数据为种子文件 (.torrent)", isOn: $settings.btSaveMetadata)
                }

                Toggle(
                    isAria2NextSelected
                        ? "强制 BT 加密（--bt-encryption=required）"
                        : "强制 BT 加密 (BT Require Crypto)",
                    isOn: $settings.btForceEncryption
                )

                if isAria2NextSelected {
                    Toggle(isOn: $settings.detachShareOnly) {
                        SettingsFieldLabel(
                            "统计并发时排除仅做种任务",
                            subtitle: "仅 aria2-next 生效（--detach-share-only），适用于 BT 与 ED2K"
                        )
                    }
                }
            }

            Section("做种与连接") {
                SettingsNumberRow("最大连接 Peer", value: $settings.btMaxPeers, unit: "个")

                if !isAria2NextSelected {
                    SettingsNumberRow(
                        "Peer 速度下限",
                        value: $settings.btRequestPeerSpeedLimit,
                        unit: "KB/s"
                    )
                }

                LabeledContent("分享率") {
                    HStack(spacing: SettingsNumberRow.accessorySpacing) {
                        TextField("", value: $settings.seedRatio, format: .number.grouping(.never))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.trailing)
                            .frame(width: SettingsNumberRow.defaultFieldWidth)

                        Color.clear
                            .frame(width: SettingsNumberRow.trailingAccessoryWidth, height: 1)
                    }
                }

                SettingsNumberRow("做种时间", value: $settings.seedTime, unit: "分钟")
            }
        }
        .formStyle(.grouped)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
        .alert(syncAlertTitle, isPresented: $showSyncAlert) {
            Button(String(localized: "确定")) {}
        } message: {
            Text(syncAlertMessage)
        }
        .alert("Tracker 已更新", isPresented: $showRestartPrompt) {
            Button(String(localized: "立即重启")) {
                EngineManager.shared.restart(settings: settings)
                taskStore.reconnectToConfiguredRPCAfterEngineRestart()
            }
            Button(String(localized: "稍后"), role: .cancel) {}
        } message: {
            Text("Tracker 列表已更新，需要重启引擎才能生效。是否立即重启？")
        }
    }

    private var probeControlsRow: some View {
        HStack(spacing: 10) {
            Button {
                toggleProbe()
            } label: {
                HStack(spacing: 6) {
                    if trackerService.isProbing {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                    }
                    Text(showProbePanel ? "关闭探测" : "探测 Tracker")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(trackerCount == 0)

            if showProbePanel {
                let onlineCount = trackerEntries.filter { $0.status == .online }.count
                let offlineCount = trackerEntries.filter { $0.status == .offline }.count
                let unknownCount = trackerEntries.filter {
                    $0.status == .unknown || $0.status == .checking
                }.count

                HStack(spacing: 8) {
                    probeStatBadge(count: onlineCount, color: .green, label: String(localized: "在线"))
                    probeStatBadge(count: offlineCount, color: .red, label: String(localized: "离线"))
                    probeStatBadge(count: unknownCount, color: .gray, label: String(localized: "未知"))
                }

                Spacer()

                if offlineCount > 0 && !trackerService.isProbing {
                    Button(action: removeOfflineTrackers) {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                            Text("移除离线")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.red)
                }
            } else {
                Spacer()
            }
        }
    }

    private func probeStatBadge(count: Int, color: Color, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(count)")
                .font(.system(size: 11, weight: .medium))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func toggleSource(url: String, enabled: Bool) {
        var selected = settings.selectedTrackerSourceURLs
        if enabled {
            if !selected.contains(url) {
                selected.append(url)
            }
        } else {
            selected.removeAll { $0 == url }
        }
        settings.selectedTrackerSourceURLs = selected
    }

    private func addCustomSource() {
        let url = customSourceInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return }

        guard TrackerService.isValidTrackerSourceURL(url) else {
            syncAlertTitle = String(localized: "无效 URL")
            syncAlertMessage = String(localized: "请输入有效的 HTTP/HTTPS URL")
            showSyncAlert = true
            return
        }

        var customURLs = settings.customTrackerSourceURLs
        guard !customURLs.contains(url) else {
            customSourceInput = ""
            return
        }

        customURLs.append(url)
        settings.customTrackerSourceURLs = customURLs

        var selected = settings.selectedTrackerSourceURLs
        if !selected.contains(url) {
            selected.append(url)
            settings.selectedTrackerSourceURLs = selected
        }

        customSourceInput = ""
    }

    private func removeCustomSource(_ url: String) {
        settings.customTrackerSourceURLs.removeAll { $0 == url }
        settings.selectedTrackerSourceURLs.removeAll { $0 == url }
    }

    private func syncTrackers() async {
        let sourceURLs = settings.selectedTrackerSourceURLs
        guard !sourceURLs.isEmpty else {
            syncAlertTitle = String(localized: "同步失败")
            syncAlertMessage = String(localized: "请先选择至少一个 Tracker 源")
            showSyncAlert = true
            return
        }

        let proxyHost = settings.proxyEnabled ? settings.proxyHost : nil
        let proxyPort = settings.proxyEnabled ? settings.proxyPort : nil

        let result = await trackerService.fetchTrackers(
            from: sourceURLs,
            proxyHost: proxyHost,
            proxyPort: proxyPort
        )

        if result.allSucceeded && result.hasData {
            settings.trackerServers = result.trackers.joined(separator: "\n")
            settings.lastTrackerSyncTime = Date().timeIntervalSince1970
            showRestartPrompt = true
        } else if result.hasData {
            settings.trackerServers = result.trackers.joined(separator: "\n")
            settings.lastTrackerSyncTime = Date().timeIntervalSince1970
            let failedList = result.failures.map { "• \($0.url)\n  \($0.reason)" }.joined(separator: "\n")
            syncAlertTitle = String(localized: "部分同步成功")
            syncAlertMessage = String(
                localized: "成功同步 \(sourceURLs.count - result.failures.count)/\(sourceURLs.count) 个源。\n\n失败:\n\(failedList)")
            showSyncAlert = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                showRestartPrompt = true
            }
        } else {
            let failedList = result.failures.map { "• \($0.url)\n  \($0.reason)" }.joined(separator: "\n")
            syncAlertTitle = String(localized: "同步失败")
            syncAlertMessage = String(localized: "所有源均同步失败:\n\(failedList)")
            showSyncAlert = true
        }
    }

    private func toggleProbe() {
        if showProbePanel {
            trackerService.cancelProbe()
            showProbePanel = false
            trackerEntries = []
        } else {
            showProbePanel = true
            trackerEntries = TrackerEntry.fromTrackerString(settings.trackerServers)
            Task { await probeAllTrackers() }
        }
    }

    private func probeAllTrackers() async {
        for index in trackerEntries.indices {
            trackerEntries[index].status = trackerEntries[index].isProbeable ? .checking : .unknown
        }

        let proxyHost = settings.proxyEnabled ? settings.proxyHost : nil
        let proxyPort = settings.proxyEnabled ? settings.proxyPort : nil

        await trackerService.probeTrackers(
            entries: trackerEntries,
            proxyHost: proxyHost,
            proxyPort: proxyPort
        ) { url, status in
            Task { @MainActor in
                if let idx = trackerEntries.firstIndex(where: { $0.url == url }) {
                    trackerEntries[idx].status = status
                }
            }
        }
    }

    private func removeOfflineTrackers() {
        let offlineURLs = Set(trackerEntries.filter { $0.status == .offline }.map(\.url))
        guard !offlineURLs.isEmpty else { return }

        let remaining = settings.trackerServers
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !offlineURLs.contains($0) }
        settings.trackerServers = remaining.joined(separator: "\n")
        trackerEntries.removeAll { $0.status == .offline }
        showRestartPrompt = true
    }
}

private struct TrackerSourcePickerContent: View {
    let selectedURLs: [String]
    let customURLs: [String]
    @Binding var customSourceInput: String
    let onToggle: (String, Bool) -> Void
    let onAddCustom: () -> Void
    let onRemoveCustom: (String) -> Void

    private let gridColumns = [
        GridItem(.flexible(minimum: 180), alignment: .leading),
        GridItem(.flexible(minimum: 180), alignment: .leading),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(TrackerPresets.groups) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 6) {
                        ForEach(group.sources) { source in
                            HStack(spacing: 6) {
                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { selectedURLs.contains(source.url) },
                                        set: { onToggle(source.url, $0) }
                                    )
                                )
                                .toggleStyle(.checkbox)
                                .controlSize(.small)
                                .labelsHidden()

                                Text(source.label)
                                    .font(.system(size: 12))
                                    .lineLimit(1)

                                if source.isCDN {
                                    Text("CDN")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.15))
                                        .clipShape(RoundedRectangle(cornerRadius: 3))
                                }
                            }
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("自定义源")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    TextField("输入 Tracker 源 URL", text: $customSourceInput)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                        .onSubmit(onAddCustom)

                    Button(action: onAddCustom) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .disabled(customSourceInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                ForEach(customURLs, id: \.self) { url in
                    HStack(spacing: 6) {
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { selectedURLs.contains(url) },
                                set: { onToggle(url, $0) }
                            )
                        )
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .labelsHidden()

                        Text(url)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        Button {
                            onRemoveCustom(url)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.red.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct TrackerProbeTableView: View {
    let entries: [TrackerEntry]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("协议")
                    .frame(width: 50, alignment: .leading)
                Text("Tracker 地址")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("状态")
                    .frame(width: 64, alignment: .center)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)

            Divider()

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        HStack(spacing: 0) {
                            Text(entry.protocolScheme.uppercased())
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(protocolColor(entry.protocolScheme))
                                .frame(width: 50, alignment: .leading)

                            Text(entry.url)
                                .font(.system(size: 11, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            probeStatusView(entry.status)
                                .frame(width: 64, alignment: .center)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(entry.status == .offline ? Color.red.opacity(0.06) : Color.clear)

                        Divider().opacity(0.5)
                    }
                }
            }
            .frame(maxHeight: 200)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func probeStatusView(_ status: TrackerProbeStatus) -> some View {
        switch status {
        case .checking:
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.6)
        case .online:
            HStack(spacing: 3) {
                Circle().fill(Color.green).frame(width: 7, height: 7)
                Text("在线")
                    .font(.system(size: 10))
                    .foregroundStyle(.green)
            }
        case .offline:
            HStack(spacing: 3) {
                Circle().fill(Color.red).frame(width: 7, height: 7)
                Text("离线")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
            }
        case .unknown:
            HStack(spacing: 3) {
                Circle().fill(Color.gray).frame(width: 7, height: 7)
                Text("未知")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
            }
        }
    }

    private func protocolColor(_ scheme: String) -> Color {
        switch scheme.lowercased() {
        case "https": .green
        case "http": .blue
        case "udp": .orange
        case "wss", "ws": .purple
        default: .gray
        }
    }
}
