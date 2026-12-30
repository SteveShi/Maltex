import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @EnvironmentObject var taskStore: TaskStore
    @EnvironmentObject var settings: SettingsStore

    @AppStorage("lastPresentedWhatsNewVersion") private var lastPresentedWhatsNewVersion = ""
    @StateObject private var engine = EngineManager.shared

    @State private var selection: TaskFilter?
    @State private var searchText = ""
    @State private var selectedTaskGids: Set<String>
    @State private var isShowingAddTask = false
    @State private var isShowingWhatsNew = false
    @State private var isInspectorPresented: Bool
    @State private var confirmTask: DownloadTask?
    @State private var pendingRevealGid: String?
    @State private var pendingDeleteGids: Set<String> = []
    @State private var showDeleteConfirm = false

    init(
        initialSelection: TaskFilter? = .downloading,
        initialSelectedTaskGids: Set<String> = [],
        initialInspectorPresented: Bool = false
    ) {
        _selection = State(initialValue: initialSelection)
        _selectedTaskGids = State(initialValue: initialSelectedTaskGids)
        _isInspectorPresented = State(initialValue: initialInspectorPresented)
    }

    private var engineStatus: EngineConnectionStatus {
        if engine.isRunning && taskStore.isConnected {
            return .normal
        }
        if engine.isRunning && taskStore.lastError == nil {
            return .connecting
        }
        return .error
    }

    private var selectedTasks: [DownloadTask] {
        taskStore.tasks.filter { selectedTaskGids.contains($0.gid) }
    }

    private var duplicateAlertBinding: Binding<Bool> {
        Binding(
            get: { taskStore.pendingDuplicateDownload != nil },
            set: {
                if !$0 {
                    taskStore.pendingDuplicateDownload = nil
                }
            }
        )
    }

    private var engineAlertBinding: Binding<Bool> {
        Binding(
            get: { taskStore.shouldPresentEngineError && taskStore.lastError != nil },
            set: {
                if !$0 {
                    taskStore.lastError = nil
                    taskStore.shouldPresentEngineError = false
                }
            }
        )
    }

    var body: some View {
        NavigationSplitView {
            TaskSidebarView(
                selection: $selection,
                tasks: taskStore.tasks,
                engineStatus: engineStatus,
                onRestartEngine: restartEngine
            )
        } detail: {
            detailContent
        }
        .inspector(isPresented: $isInspectorPresented) {
            TaskInspectorView(
                selectedTasks: selectedTasks,
                engineCapabilities: taskStore.engineCapabilities,
                onResume: { taskStore.resumeTasks(gids: $0) },
                onPause: { taskStore.pauseTasks(gids: $0) },
                onDelete: requestDelete,
                onFetchPeers: { await taskStore.fetchPeers(gid: $0) },
                onFetchServers: { await taskStore.fetchServers(gid: $0) },
                onFetchOptions: { await taskStore.fetchTaskOptions(gid: $0) },
                onUpdateSelectedFiles: { gid, indices in
                    await taskStore.updateSelectedFiles(gid: gid, selectedIndices: indices)
                },
                onMoveDownload: { gid, dir in
                    await taskStore.moveDownload(gid: gid, to: dir)
                },
                onForceBtAnnounce: { await taskStore.forceBtAnnounce(gid: $0) },
                onForceBtRecheck: { await taskStore.forceBtRecheck(gid: $0) },
                onUpdateFilePriority: { gid, fileIndex, priority in
                    await taskStore.updateFilePriority(gid: gid, fileIndex: fileIndex, priority: priority)
                },
                onFinishMedia: { await taskStore.finishMedia(gid: $0) },
                onRetryMedia: { await taskStore.retryMedia(gid: $0) }
            )
            .inspectorColumnWidth(min: 300, ideal: 360, max: 480)
        }
        .sheet(isPresented: $isShowingAddTask) {
            AddTaskView()
                .environmentObject(taskStore)
                .environmentObject(settings)
        }
        .sheet(isPresented: $isShowingWhatsNew) {
            WhatsNewSheetView()
        }
        .sheet(item: $confirmTask) { snapshotTask in
            TorrentConfirmView(task: snapshotTask) { path, selectedIndices in
                var options = ["dir": path]
                if !selectedIndices.isEmpty {
                    let sortedIndices = selectedIndices.compactMap { Int($0) }.sorted()
                    let indexString = sortedIndices.map { String($0) }.joined(separator: ",")
                    options["select-file"] = indexString
                }
                taskStore.resumeTask(gid: snapshotTask.gid, options: options)
                confirmTask = nil
            } onCancel: {
                taskStore.removeTasks(gids: [snapshotTask.gid])
                confirmTask = nil
            }
            .environmentObject(taskStore)
            .environmentObject(settings)
        }
        .onDrop(of: [.fileURL], isTargeted: nil, perform: handleDrop)
        .task(presentWhatsNewIfNeeded)
        .onReceive(NotificationCenter.default.publisher(for: .maltexShowWhatsNew)) { _ in
            isShowingWhatsNew = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .maltexToggleInspector)) { _ in
            withAnimation(.easeInOut(duration: 0.2)) {
                isInspectorPresented.toggle()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .maltexNewTask)) { _ in
            isShowingAddTask = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .maltexRefreshTasks)) { _ in
            taskStore.fetchTasks()
        }
        .onChange(of: taskStore.lastAddedGid) {
            handleLastAddedGidChange()
        }
        .onChange(of: taskStore.tasks) {
            if let gid = pendingRevealGid {
                revealAddedTaskIfReady(gid: gid)
            }
            checkPendingMagnetConfirm()
        }
        .onChange(of: taskStore.pendingMagnetConfirmGid) {
            checkPendingMagnetConfirm()
        }
        .onChange(of: selection) {
            selectedTaskGids.removeAll()
        }
        .alert("删除任务", isPresented: $showDeleteConfirm) {
            Button(role: .destructive) {
                confirmDelete(deleteFiles: true)
            } label: {
                Text("删除任务和文件")
            }
            Button(String(localized: "仅删除任务")) {
                confirmDelete(deleteFiles: false)
            }
            Button(role: .cancel) {
                pendingDeleteGids = []
            } label: {
                Text("取消")
            }
        } message: {
            Text(
                "将删除 \(pendingDeleteGids.count) 个任务。“删除任务和文件”会一并删除已下载到磁盘的文件，且不可恢复。"
            )
        }
        .alert("引擎错误", isPresented: engineAlertBinding) {
            Button("重试", action: restartEngine)
            Button("取消", role: .cancel) {
                taskStore.lastError = nil
                taskStore.shouldPresentEngineError = false
            }
        } message: {
            if let error = taskStore.lastError {
                Text(error)
            }
        }
        .alert("任务已存在", isPresented: duplicateAlertBinding) {
            if taskStore.pendingDuplicateDownload?.canAutoRedownload == true {
                Button("重新下载", role: .destructive) {
                    taskStore.forceRedownload()
                }
                Button("取消", role: .cancel) {
                    taskStore.pendingDuplicateDownload = nil
                }
            } else {
                Button("确定", role: .cancel) {
                    taskStore.pendingDuplicateDownload = nil
                }
            }
        } message: {
            if taskStore.pendingDuplicateDownload?.canAutoRedownload == true {
                Text("相同的下载任务已在列表中。是否删除已有任务并重新下载？")
            } else {
                Text("相同的种子任务已在列表中。请先在任务列表中删除已有任务，然后再尝试添加。")
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        if let filter = selection {
            TaskListView(
                filter: filter,
                selection: $selection,
                selectedTaskGids: $selectedTaskGids,
                searchText: $searchText,
                isShowingAddTask: $isShowingAddTask,
                isInspectorPresented: $isInspectorPresented,
                onRequestDelete: requestDelete
            )
        } else {
            ContentUnavailableView("请选择一个分类", systemImage: "sidebar.left")
        }
    }

    private func presentWhatsNewIfNeeded() {
        let whatsNewVersion = "1.2.7"
        if lastPresentedWhatsNewVersion != whatsNewVersion {
            lastPresentedWhatsNewVersion = whatsNewVersion
            isShowingWhatsNew = true
        }
    }

    private func restartEngine() {
        taskStore.lastError = nil
        taskStore.shouldPresentEngineError = false
        EngineManager.shared.restart(settings: settings)
        taskStore.reconnectToConfiguredRPCAfterEngineRestart()
    }

    private func requestDelete(_ gids: Set<String>) {
        guard !gids.isEmpty else { return }
        pendingDeleteGids = gids
        showDeleteConfirm = true
    }

    private func confirmDelete(deleteFiles: Bool) {
        let gids = pendingDeleteGids
        taskStore.removeTasks(gids: gids, deleteFiles: deleteFiles)
        selectedTaskGids.subtract(gids)
        pendingDeleteGids = []
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url = url, url.pathExtension.lowercased() == "torrent" else { return }
                Task { @MainActor in
                    taskStore.addTorrent(at: url.path)
                }
            }
        }
        return true
    }

    private func handleLastAddedGidChange() {
        if let gid = taskStore.lastAddedGid {
            pendingRevealGid = gid
            revealAddedTaskIfReady(gid: gid)
            taskStore.lastAddedGid = nil
        }
    }

    private func revealAddedTaskIfReady(gid: String) {
        if taskStore.isPendingMagnetMetadata(gid: gid) {
            pendingRevealGid = nil
            return
        }

        guard let task = taskStore.tasks.first(where: { $0.gid == gid }) else { return }

        if task.bittorrent != nil && task.status == .paused {
            guard !task.files.isEmpty else { return }
            confirmTask = task
            pendingRevealGid = nil
            return
        }

        selectedTaskGids = [gid]
        pendingRevealGid = nil
    }

    private func checkPendingMagnetConfirm() {
        guard let gid = taskStore.pendingMagnetConfirmGid else { return }
        if let task = taskStore.tasks.first(where: { $0.gid == gid }) {
            confirmTask = task
            selectedTaskGids = [gid]
            taskStore.pendingMagnetConfirmGid = nil
        }
    }
}
