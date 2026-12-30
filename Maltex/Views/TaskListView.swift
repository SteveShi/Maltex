import AppKit
import SwiftUI

struct TaskListView: View {
    @EnvironmentObject private var taskStore: TaskStore

    let filter: TaskFilter
    @Binding var selection: TaskFilter?
    @Binding var selectedTaskGids: Set<String>
    @Binding var searchText: String
    @Binding var isShowingAddTask: Bool
    @Binding var isInspectorPresented: Bool
    let onRequestDelete: (Set<String>) -> Void

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredTasks: [DownloadTask] {
        filter.filter(taskStore.tasks, searchText: searchText)
    }

    private var allSearchMatchCount: Int {
        guard !trimmedSearch.isEmpty, filter != .all else { return 0 }
        return TaskFilter.all.filter(taskStore.tasks, searchText: searchText).count
    }

    private var visibleGids: Set<String> {
        Set(filteredTasks.map(\.gid))
    }

    private var selectedTasks: [DownloadTask] {
        taskStore.tasks.filter { selectedTaskGids.contains($0.gid) }
    }

    private var isAllSelected: Bool {
        !visibleGids.isEmpty && selectedTaskGids.isSuperset(of: visibleGids)
    }

    private var canResumeSelected: Bool {
        selectedTasks.contains {
            $0.status == .paused || $0.status == .error || $0.status == .waiting
        }
    }

    private var canPauseSelected: Bool {
        selectedTasks.contains { $0.status == .active || $0.status == .waiting }
    }

    private var canStopSelected: Bool {
        selectedTasks.contains { !$0.isDownloadComplete && $0.status != .error }
    }

    var body: some View {
        List(selection: $selectedTaskGids) {
            ForEach(filteredTasks) { task in
                TaskRowView(
                    task: task,
                    onTogglePauseResume: { togglePauseResume(for: task) },
                    onRevealInFinder: { TaskFinderService.reveal(url: $0) }
                )
                .tag(task.gid)
            }
        }
        .listStyle(.inset)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
        .overlay {
            if filteredTasks.isEmpty {
                emptyStateView
            }
        }
        .contextMenu(forSelectionType: String.self) { gids in
            contextMenuContent(for: gids)
        } primaryAction: { gids in
            handlePrimaryAction(for: gids)
        }
        .navigationTitle(filter.localizedTitle)
        .searchable(text: $searchText, placement: .toolbar, prompt: Text("搜索任务"))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainStatusBarView(
                visibleCount: filteredTasks.count,
                selectedCount: selectedTaskGids.intersection(visibleGids).count,
                downloadSpeed: taskStore.totalDownloadSpeed,
                uploadSpeed: taskStore.totalUploadSpeed
            )
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                newTaskToolbarButton
            }

            // macOS 26 起用固定 ToolbarSpacer 切成独立原生 Glass 胶囊簇；旧系统保持连续按钮行。
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                resumeToolbarButton
                pauseToolbarButton
                deleteToolbarButton
                moreActionsToolbarMenu
            }

            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                inspectorToolbarButton
            }
        }
        .onChange(of: visibleGids) { _, newVisibleGids in
            let orphaned = selectedTaskGids.subtracting(newVisibleGids)
            if !orphaned.isEmpty {
                selectedTaskGids.subtract(orphaned)
            }
        }
    }

    private var newTaskToolbarButton: some View {
        Button(action: openNewTask) {
            Label(String(localized: "新建任务"), systemImage: "plus")
        }
        .help(String(localized: "创建新下载任务 (⌘N)"))
    }

    private var resumeToolbarButton: some View {
        Button(action: resumeSelected) {
            Label(String(localized: "开始"), systemImage: "play.fill")
        }
        .disabled(!canResumeSelected)
        .help(String(localized: "开始选中任务"))
    }

    private var pauseToolbarButton: some View {
        Button(action: pauseSelected) {
            Label(String(localized: "暂停"), systemImage: "pause.fill")
        }
        .disabled(!canPauseSelected)
        .help(String(localized: "暂停选中任务"))
    }

    private var deleteToolbarButton: some View {
        Button(action: deleteSelected) {
            Label(String(localized: "删除"), systemImage: "trash")
        }
        .disabled(selectedTaskGids.isEmpty)
        .help(String(localized: "删除选中任务"))
    }

    private var moreActionsToolbarMenu: some View {
        Menu {
            Button(action: stopSelected) {
                Label(String(localized: "停止"), systemImage: "stop.fill")
            }
            .disabled(!canStopSelected)

            Divider()

            Button(action: toggleSelectAll) {
                Label(selectAllTitle, systemImage: selectAllIcon)
            }
            .disabled(filteredTasks.isEmpty)

            Button(action: refreshTasks) {
                Label(String(localized: "刷新列表"), systemImage: "arrow.clockwise")
            }
        } label: {
            Label(String(localized: "更多操作"), systemImage: "ellipsis.circle")
        }
        .help(String(localized: "更多操作"))
    }

    private var selectAllTitle: String {
        isAllSelected ? String(localized: "取消全选") : String(localized: "全选")
    }

    private var selectAllIcon: String {
        isAllSelected ? "checkmark.square.fill" : "checkmark.square"
    }

    private var inspectorToolbarButton: some View {
        Button(action: toggleInspector) {
            Label(String(localized: "任务详情"), systemImage: "sidebar.right")
        }
        .help(String(localized: "显示或隐藏任务详情 (⌘I)"))
    }

    @ViewBuilder
    private var emptyStateView: some View {
        if !trimmedSearch.isEmpty {
            ContentUnavailableView {
                Label("未找到匹配任务", systemImage: "magnifyingglass")
            } description: {
                Text(String(format: String(localized: "当前分类中没有与“%@”相关的任务"), trimmedSearch))
            } actions: {
                if allSearchMatchCount > 0 {
                    Button(
                        String(
                            format: String(localized: "在“所有任务”中查看 (%lld)"),
                            Int64(allSearchMatchCount)
                        )
                    ) {
                        selection = .all
                    }
                    .maltexGlassButtonStyle(prominent: true)
                }

                Button("清除搜索") {
                    searchText = ""
                }
                .maltexGlassButtonStyle(prominent: false)
            }
        } else {
            ContentUnavailableView {
                Label(filter.emptyTitle, systemImage: filter.systemImage)
            } description: {
                Text(filter.emptyDescription)
            } actions: {
                if filter.showsPrimaryAddActionWhenEmpty {
                    Button(action: openNewTask) {
                        Label("新建任务", systemImage: "plus")
                    }
                    .maltexGlassButtonStyle(prominent: true)
                }
            }
        }
    }

    @ViewBuilder
    private func contextMenuContent(for gids: Set<String>) -> some View {
        let targets = taskStore.tasks.filter { gids.contains($0.gid) }

        if targets.isEmpty {
            Button(action: openNewTask) {
                Label(String(localized: "新建任务"), systemImage: "plus")
            }

            Button(action: refreshTasks) {
                Label(String(localized: "刷新列表"), systemImage: "arrow.clockwise")
            }
        } else if targets.count == 1, let task = targets.first {
            Button {
                togglePauseResume(for: task)
            } label: {
                Label(
                    task.status == .active
                        ? String(localized: "暂停")
                        : String(localized: "开始"),
                    systemImage: task.status == .active ? "pause.fill" : "play.fill"
                )
            }
            .disabled(task.isDownloadComplete)

            Button {
                taskStore.stopTasks(gids: [task.gid])
            } label: {
                Label(String(localized: "停止"), systemImage: "stop.fill")
            }
            .disabled(task.isDownloadComplete)

            if let url = task.revealURL() {
                Button {
                    TaskFinderService.reveal(url: url)
                } label: {
                    Label(String(localized: "在 Finder 中显示"), systemImage: "folder")
                }
            }

            let downloadURLs = task.downloadURLs
            if !downloadURLs.isEmpty {
                Button {
                    TaskFinderService.copyToClipboard(downloadURLs.joined(separator: "\n"))
                } label: {
                    Label(String(localized: "复制下载链接"), systemImage: "link")
                }
            }

            if let link = task.shareLink {
                Button {
                    TaskFinderService.copyToClipboard(link)
                } label: {
                    Label(String(localized: "复制磁力/ED2K 链接"), systemImage: "link.badge.plus")
                }
            }

            // 以下扩展操作严格按内核能力隔离，标准 aria2c 下不出现任何入口。
            if taskStore.engineCapabilities.supportsMoveDownload && task.canMoveDownload {
                Button {
                    moveDownloadDirectory(for: task)
                } label: {
                    Label(String(localized: "移动下载目录…"), systemImage: "folder.badge.gearshape")
                }
            }

            if taskStore.engineCapabilities.supportsMediaDownloads && task.canFinishLiveMedia {
                Button {
                    Task { _ = await taskStore.finishMedia(gid: task.gid) }
                } label: {
                    Label(String(localized: "结束录制并保存"), systemImage: "stop.circle")
                }
            }

            if taskStore.engineCapabilities.supportsBtExtendedActions
                && task.isBitTorrent && task.status == .active
            {
                Button {
                    Task { _ = await taskStore.forceBtAnnounce(gid: task.gid) }
                } label: {
                    Label(
                        String(localized: "重新汇报 Tracker"),
                        systemImage: "antenna.radiowaves.left.and.right"
                    )
                }

                Button {
                    Task { _ = await taskStore.forceBtRecheck(gid: task.gid) }
                } label: {
                    Label(String(localized: "校验文件完整性"), systemImage: "checkmark.shield")
                }
            }

            Divider()

            Button {
                selectedTaskGids = [task.gid]
                withAnimation(.easeInOut(duration: 0.2)) {
                    isInspectorPresented = true
                }
            } label: {
                Label(String(localized: "显示任务详情"), systemImage: "sidebar.right")
            }

            Divider()

            Button(role: .destructive) {
                onRequestDelete([task.gid])
            } label: {
                Label(String(localized: "删除"), systemImage: "trash")
            }
        } else {
            let targetGids = Set(targets.map(\.gid))
            let canResume = targets.contains {
                $0.status == .paused || $0.status == .error || $0.status == .waiting
            }
            let canPause = targets.contains { $0.status == .active || $0.status == .waiting }
            let canStop = targets.contains { !$0.isDownloadComplete && $0.status != .error }

            Button {
                taskStore.resumeTasks(gids: targetGids)
            } label: {
                Label(String(localized: "全部开始"), systemImage: "play.fill")
            }
            .disabled(!canResume)

            Button {
                taskStore.pauseTasks(gids: targetGids)
            } label: {
                Label(String(localized: "全部暂停"), systemImage: "pause.fill")
            }
            .disabled(!canPause)

            Button {
                taskStore.stopTasks(gids: targetGids)
            } label: {
                Label(String(localized: "停止"), systemImage: "stop.fill")
            }
            .disabled(!canStop)

            Divider()

            Button(role: .destructive) {
                onRequestDelete(targetGids)
            } label: {
                Label(String(localized: "删除选中任务"), systemImage: "trash")
            }
        }
    }

    private func togglePauseResume(for task: DownloadTask) {
        if task.status == .active {
            taskStore.pauseTasks(gids: [task.gid])
        } else {
            taskStore.resumeTasks(gids: [task.gid])
        }
    }

    private func moveDownloadDirectory(for task: DownloadTask) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if !task.dir.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: task.dir)
        }
        guard panel.runModal() == .OK, let targetURL = panel.url else { return }
        let targetPath = targetURL.path
        guard targetPath != task.dir else { return }
        Task {
            _ = await taskStore.moveDownload(gid: task.gid, to: targetPath)
        }
    }

    private func handlePrimaryAction(for gids: Set<String>) {
        guard !gids.isEmpty else { return }
        selectedTaskGids = gids
        withAnimation(.easeInOut(duration: 0.2)) {
            isInspectorPresented = true
        }
    }

    private func openNewTask() {
        isShowingAddTask = true
    }

    private func resumeSelected() {
        taskStore.resumeTasks(gids: selectedTaskGids)
    }

    private func pauseSelected() {
        taskStore.pauseTasks(gids: selectedTaskGids)
    }

    private func stopSelected() {
        taskStore.stopTasks(gids: selectedTaskGids)
    }

    private func deleteSelected() {
        onRequestDelete(selectedTaskGids)
    }

    private func toggleSelectAll() {
        if isAllSelected {
            selectedTaskGids.subtract(visibleGids)
        } else {
            selectedTaskGids.formUnion(visibleGids)
        }
    }

    private func refreshTasks() {
        taskStore.fetchTasks()
    }

    private func toggleInspector() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isInspectorPresented.toggle()
        }
    }
}
