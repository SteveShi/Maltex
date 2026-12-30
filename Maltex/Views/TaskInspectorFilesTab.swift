import SwiftUI

struct InspectorFilesTab: View {
    let task: DownloadTask
    let onUpdateSelectedFiles: (String, Set<String>) async -> Bool
    var supportsFilePriority: Bool = false
    var onUpdateFilePriority: ((String, String, DownloadFile.FilePriority) async -> Bool)? = nil

    @State private var searchText = ""
    @State private var draftSelectedIndices: Set<String> = []
    @State private var isApplyingSelection = false
    @State private var applyError: String?
    @State private var updatingPriorityFileIndex: String?

    private var canEditFilePriority: Bool {
        supportsFilePriority
            && (task.status == .active || task.status == .waiting || task.status == .paused)
    }

    private var currentSelectedIndices: Set<String> {
        Set(task.files.filter(\.isSelected).map(\.index))
    }

    private var hasUnsavedChanges: Bool {
        task.canEditFileSelection && draftSelectedIndices != currentSelectedIndices
    }

    private var effectiveSelectedIndices: Set<String> {
        task.canEditFileSelection ? draftSelectedIndices : currentSelectedIndices
    }

    private var sortedFiles: [DownloadFile] {
        let base = task.files.sorted {
            $0.relativePath(baseDir: task.dir)
                .localizedStandardCompare($1.relativePath(baseDir: task.dir)) == .orderedAscending
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return base }
        return base.filter {
            $0.relativePath(baseDir: task.dir).localizedCaseInsensitiveContains(query)
        }
    }

    private var selectedTotalBytes: Int64 {
        task.files
            .filter { effectiveSelectedIndices.contains($0.index) }
            .reduce(0) { $0 + $1.length }
    }

    private var allFileIndices: Set<String> {
        Set(task.files.map(\.index))
    }

    var body: some View {
        if task.files.isEmpty {
            InspectorEmptyNoticeCard(
                systemImage: "doc.questionmark",
                title: "暂无文件信息",
                description: "正在等待任务元数据解析完成。"
            )
        } else {
            VStack(alignment: .leading, spacing: 10) {
                summaryHeader

                if task.files.count > 8 {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("搜索文件名", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.callout)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 0.5)
                    )
                }

                if hasUnsavedChanges || applyError != nil {
                    pendingSelectionBar
                }

                if sortedFiles.isEmpty {
                    InspectorEmptyNoticeCard(
                        systemImage: "magnifyingglass",
                        title: "无匹配文件",
                        description: "尝试调整或清空搜索关键词。"
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(sortedFiles, id: \.index) { file in
                            InspectorFileRow(
                                file: file,
                                baseDir: task.dir,
                                isEditable: task.canEditFileSelection,
                                isSelected: effectiveSelectedIndices.contains(file.index),
                                canEditPriority: canEditFilePriority,
                                isUpdatingPriority: updatingPriorityFileIndex == file.index,
                                onToggle: { toggleSelection(for: file.index) },
                                onChangePriority: { newPriority in
                                    updatePriority(for: file.index, to: newPriority)
                                }
                            )

                            if file.index != sortedFiles.last?.index {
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
            .onAppear {
                syncDraftFromTask(force: true)
            }
            .onChange(of: task.gid) {
                searchText = ""
                applyError = nil
                syncDraftFromTask(force: true)
            }
            .onChange(of: currentSelectedIndices) { oldValue, newValue in
                if !isApplyingSelection && draftSelectedIndices == oldValue {
                    draftSelectedIndices = newValue
                }
            }
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 8) {
            Text(
                String(
                    format: String(localized: "已选 %lld / %lld · %@"),
                    Int64(effectiveSelectedIndices.count),
                    Int64(task.files.count),
                    ByteCountFormatterUtil.string(fromByteCount: selectedTotalBytes)
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()

            Spacer(minLength: 4)

            if task.canEditFileSelection {
                Button {
                    applyError = nil
                    if draftSelectedIndices.count == allFileIndices.count {
                        if let first = sortedFiles.first?.index {
                            draftSelectedIndices = [first]
                        }
                    } else {
                        draftSelectedIndices = allFileIndices
                    }
                } label: {
                    Text(
                        draftSelectedIndices.count == allFileIndices.count
                            ? String(localized: "仅保留首个")
                            : String(localized: "全选")
                    )
                    .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .disabled(isApplyingSelection)
            }
        }
    }

    private var pendingSelectionBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if draftSelectedIndices.isEmpty {
                    Text("请至少选择一个文件")
                        .font(.caption)
                        .foregroundStyle(.red)
                } else {
                    Text("已修改文件选择")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                }

                Spacer(minLength: 4)

                Button("还原") {
                    applyError = nil
                    syncDraftFromTask(force: true)
                }
                .maltexGlassButtonStyle(prominent: false)
                .controlSize(.small)
                .disabled(isApplyingSelection)

                Button {
                    applySelectionChanges()
                } label: {
                    if isApplyingSelection {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Text("应用")
                    }
                }
                .maltexGlassButtonStyle(prominent: true)
                .controlSize(.small)
                .disabled(draftSelectedIndices.isEmpty || isApplyingSelection)
            }

            if let applyError {
                Text(applyError)
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
        }
        .padding(10)
        .modifier(PendingSelectionBarSurface())
    }

    private func toggleSelection(for index: String) {
        guard task.canEditFileSelection, !isApplyingSelection else { return }
        applyError = nil
        if draftSelectedIndices.contains(index) {
            draftSelectedIndices.remove(index)
        } else {
            draftSelectedIndices.insert(index)
        }
    }

    private func syncDraftFromTask(force: Bool) {
        if force {
            draftSelectedIndices = currentSelectedIndices
        }
    }

    private func applySelectionChanges() {
        guard !draftSelectedIndices.isEmpty else { return }
        let targetGid = task.gid
        let indicesToApply = draftSelectedIndices
        isApplyingSelection = true
        applyError = nil

        Task { @MainActor in
            let success = await onUpdateSelectedFiles(targetGid, indicesToApply)
            isApplyingSelection = false
            if !success {
                applyError = String(localized: "应用文件选择失败，请稍后重试")
            }
        }
    }

    private func updatePriority(for fileIndex: String, to priority: DownloadFile.FilePriority) {
        guard canEditFilePriority, updatingPriorityFileIndex == nil else { return }
        guard let handler = onUpdateFilePriority else { return }
        let targetGid = task.gid
        updatingPriorityFileIndex = fileIndex
        applyError = nil

        Task { @MainActor in
            let ok = await handler(targetGid, fileIndex, priority)
            updatingPriorityFileIndex = nil
            if !ok {
                applyError = String(localized: "更新文件优先级失败，请稍后重试")
            }
        }
    }
}

private struct InspectorFileRow: View {
    let file: DownloadFile
    let baseDir: String
    let isEditable: Bool
    let isSelected: Bool
    let canEditPriority: Bool
    let isUpdatingPriority: Bool
    let onToggle: () -> Void
    let onChangePriority: (DownloadFile.FilePriority) -> Void

    private var existingURL: URL? {
        file.existingURL()
    }

    private var relativeDisplayPath: String {
        file.relativePath(baseDir: baseDir)
    }

    private var subfolderHint: String? {
        let dirPart = (relativeDisplayPath as NSString).deletingLastPathComponent
        return dirPart.isEmpty ? nil : dirPart
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isEditable {
                Toggle(
                    "",
                    isOn: Binding(
                        get: { isSelected },
                        set: { _ in onToggle() }
                    )
                )
                .labelsHidden()
                .toggleStyle(.checkbox)
                .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(file.fileName)
                        .font(.callout)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    if !isSelected {
                        InspectorTagPill(text: String(localized: "已跳过"), tint: .secondary)
                    }

                    if canEditPriority, let currentPriority = file.priority {
                        Menu {
                            ForEach([DownloadFile.FilePriority.top, .high, .normal, .off]) { option in
                                Button {
                                    guard option != currentPriority else { return }
                                    onChangePriority(option)
                                } label: {
                                    if option == currentPriority {
                                        Label(option.localizedName, systemImage: "checkmark")
                                    } else {
                                        Text(option.localizedName)
                                    }
                                }
                            }
                        } label: {
                            if isUpdatingPriority {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Text(currentPriority.localizedName)
                                    .font(.caption2)
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .controlSize(.mini)
                        .fixedSize()
                        .disabled(isUpdatingPriority)
                    }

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

                if let subfolderHint {
                    Text(subfolderHint)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                TaskProgressBar(
                    progress: file.progressFraction,
                    tint: isSelected ? .accentColor : .secondary,
                    height: 4
                )
                .opacity(isSelected ? 1.0 : 0.45)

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
        .opacity(isSelected ? 1.0 : 0.72)
    }
}

/// macOS 26 用玻璃材质承接“待应用修改”浮层；旧系统保留静态填充描边。
private struct PendingSelectionBarSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(
                .regular.tint(.accentColor.opacity(0.12)),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.28), lineWidth: 0.5)
                )
        }
    }
}
