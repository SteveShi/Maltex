import SwiftUI

struct TaskInspectorView: View {
    let selectedTasks: [DownloadTask]
    let onResume: (Set<String>) -> Void
    let onPause: (Set<String>) -> Void
    let onDelete: (Set<String>) -> Void

    var body: some View {
        Group {
            if selectedTasks.count == 1, let task = selectedTasks.first {
                SingleTaskInspectorContent(
                    task: task,
                    onResume: { onResume([task.gid]) },
                    onPause: { onPause([task.gid]) }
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

private struct SingleTaskInspectorContent: View {
    @Environment(\.colorScheme) private var colorScheme

    let task: DownloadTask
    let onResume: () -> Void
    let onPause: () -> Void

    private var revealURL: URL? {
        task.revealURL()
    }

    private var primaryLink: String? {
        task.downloadURLs.first ?? task.shareLink
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                actionStrip
                overviewCard
                if !task.files.isEmpty {
                    filesCard
                }
            }
            .padding(16)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 12) {
            TaskTypeBadge(
                systemImage: task.statusIconName,
                fillColor: task.statusColor.opacity(colorScheme == .dark ? 0.22 : 0.12),
                iconColor: task.statusColor,
                size: 40,
                cornerRadius: 10,
                iconFontSize: 18
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(task.displayName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .textSelection(.enabled)

                HStack(spacing: 6) {
                    TaskStatusPill(
                        title: task.localizedDisplayStatusName,
                        tint: task.statusColor
                    )

                    Text(task.gid)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var actionStrip: some View {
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
                .buttonStyle(.bordered)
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
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(String(localized: "在 Finder 中显示"))
            }

            if let link = primaryLink {
                Button {
                    TaskFinderService.copyToClipboard(link)
                } label: {
                    Label(String(localized: "复制链接"), systemImage: "link")
                        .labelStyle(.titleAndIcon)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private var overviewCard: some View {
        InspectorSectionCard(title: "传输概览") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(task.progressPercentageText)
                            .font(.system(.title3, weight: .semibold))
                            .monospacedDigit()

                        Spacer()

                        Text(
                            "\(ByteCountFormatterUtil.string(fromByteCount: task.completedLength)) / \(ByteCountFormatterUtil.string(fromByteCount: task.totalLength))"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }

                    TaskProgressBar(
                        progress: task.progressFraction,
                        tint: task.statusColor,
                        height: 6
                    )
                }

                Divider()

                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                    InspectorKeyValueRow(label: "状态", value: task.localizedDisplayStatusName)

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
    }

    private var filesCard: some View {
        let title = String(format: String(localized: "文件列表 (%@)"), "\(task.files.count)")
        return InspectorSectionCard(rawTitle: title) {
            VStack(spacing: 0) {
                ForEach(task.files, id: \.index) { file in
                    InspectorFileRow(file: file)

                    if file.index != task.files.last?.index {
                        Divider()
                            .padding(.vertical, 8)
                    }
                }
            }
        }
    }
}

private struct InspectorFileRow: View {
    let file: DownloadFile

    private var existingURL: URL? {
        file.existingURL()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(file.fileName)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                if let url = existingURL {
                    Button {
                        TaskFinderService.reveal(url: url)
                    } label: {
                        Image(systemName: "folder")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "在 Finder 中显示"))
                }
            }

            TaskProgressBar(
                progress: file.progressFraction,
                tint: .accentColor,
                height: 4
            )

            HStack {
                Text(
                    "\(ByteCountFormatterUtil.string(fromByteCount: file.completedLength)) / \(ByteCountFormatterUtil.string(fromByteCount: file.length))"
                )
                Spacer()
                Text("\(Int((file.progressFraction * 100).rounded()))%")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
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

    private var totalDownloadSpeed: Int64 {
        tasks.reduce(0) { $0 + $1.downloadSpeed }
    }

    private var totalUploadSpeed: Int64 {
        tasks.reduce(0) { $0 + $1.uploadSpeed }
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
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                        InspectorKeyValueRow(
                            label: "总大小",
                            value: ByteCountFormatterUtil.string(fromByteCount: totalLength)
                        )
                        InspectorKeyValueRow(
                            label: "已完成",
                            value: ByteCountFormatterUtil.string(fromByteCount: completedLength)
                        )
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

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            onResume(gids)
                        } label: {
                            Label(String(localized: "全部开始"), systemImage: "play.fill")
                                .labelStyle(.titleAndIcon)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!canResumeAny)

                        Button {
                            onPause(gids)
                        } label: {
                            Label(String(localized: "全部暂停"), systemImage: "pause.fill")
                                .labelStyle(.titleAndIcon)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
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
                    .buttonStyle(.bordered)
                }
            }
            .padding(16)
        }
    }
}

private struct InspectorSectionCard<Content: View>: View {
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

private struct InspectorKeyValueRow: View {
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
