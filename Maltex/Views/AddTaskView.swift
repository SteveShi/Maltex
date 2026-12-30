import SwiftUI
import UniformTypeIdentifiers

struct AddTaskView: View {
    @Environment(\.dismiss) var dismiss
    @State private var urls: String = ""
    @State private var selectedTorrentPath: String?
    @State private var downloadPath: String = ""
    @FocusState private var isFieldFocused: Bool
    @EnvironmentObject var taskStore: TaskStore
    @EnvironmentObject var settings: SettingsStore

    /// ED2K 与迅雷链接仅实验内核 aria2-next 支持。
    private var supportsExperimentalLinks: Bool {
        taskStore.isConnected
            ? taskStore.engineCapabilities.supportsExperimentalLinks
            : (settings.aria2BinarySource == .bundledAria2Next)
    }

    private var supportsMediaStreams: Bool {
        taskStore.isConnected
            ? taskStore.engineCapabilities.supportsMediaDownloads
            : (settings.aria2BinarySource == .bundledAria2Next)
    }

    private var inputHint: String {
        if supportsExperimentalLinks && supportsMediaStreams {
            return String(localized: "输入下载链接 (HTTP/HTTPS/Magnet/ED2K/迅雷/HLS/DASH)")
        }
        if supportsExperimentalLinks {
            return String(localized: "输入下载链接 (HTTP/HTTPS/Magnet/ED2K/迅雷)")
        }
        return String(localized: "输入下载链接 (HTTP/HTTPS/Magnet)")
    }

    /// 输入内容是否包含仅实验内核支持的链接（ED2K / 迅雷 / HLS / DASH）。
    private var hasExperimentalOnlyLinks: Bool {
        let lines = urls.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return lines.contains { line in
            if line.hasPrefix("ed2k://") || line.hasPrefix("thunder://") {
                return !supportsExperimentalLinks
            }
            if !supportsMediaStreams {
                let withoutFragment = line.components(separatedBy: "#").first ?? line
                let cleanPath = withoutFragment.components(separatedBy: "?").first ?? withoutFragment
                if cleanPath.hasSuffix(".m3u8") || cleanPath.hasSuffix(".mpd") {
                    return true
                }
            }
            return false
        }
    }

    /// 标准内核下输入了仅 aria2-next 支持的链接时需要警告。
    private var showsKernelWarning: Bool {
        hasExperimentalOnlyLinks
    }

    private func switchToExperimentalKernel() {
        settings.aria2BinarySource = .bundledAria2Next
        EngineManager.shared.restart(settings: settings)
        taskStore.reconnectToConfiguredRPCAfterEngineRestart()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建下载任务")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 8) {
                Text(inputHint)
                    .font(.caption)
                    .foregroundColor(.secondary)

                TextField("", text: $urls, axis: .vertical)
                    .focused($isFieldFocused)
                    .lineLimit(5, reservesSpace: true)
                    .textFieldStyle(.plain)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.3))
                    )
            }

            if showsKernelWarning {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text("ED2K / 迅雷 / HLS / DASH 链接需要实验内核 aria2-next，当前为标准内核，添加后会下载失败或仅下载索引文件。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("切换到实验内核") {
                        switchToExperimentalKernel()
                    }
                    .buttonStyle(.link)
                    .fixedSize()
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.orange.opacity(0.12))
                )
            }

            HStack {
                Button(action: selectTorrentFile) {
                    Label(
                        selectedTorrentPath == nil
                            ? String(localized: "选择种子文件...") : String(localized: "更改种子文件"),
                        systemImage: "doc.badge.plus")
                }
                .buttonStyle(.link)

                if let path = selectedTorrentPath {
                    Text((path as NSString).lastPathComponent)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Button(action: { selectedTorrentPath = nil }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("下载位置")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    TextField("", text: $downloadPath)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Button("选择...") {
                        selectDownloadFolder()
                    }
                    .maltexGlassButtonStyle(prominent: false)
                }
            }

            GlassGroupContainer(spacing: 8) {
                HStack {
                    Button("取消") {
                        dismiss()
                    }
                    .maltexGlassButtonStyle(prominent: false)
                    .keyboardShortcut(.cancelAction)

                    Spacer()

                    Button("立即下载") {
                        submitTasks()
                    }
                    .maltexGlassButtonStyle(prominent: true)
                    .disabled(
                        urls.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            && selectedTorrentPath == nil
                    )
                    .keyboardShortcut(.defaultAction)
                }
                .padding(.top, 8)
            }
        }
        .padding()
        .frame(width: 480)
        .onAppear {
            if downloadPath.isEmpty {
                downloadPath = settings.downloadPath
            }

            // Check clipboard
            if let clipboardString = NSPasteboard.general.string(forType: .string) {
                let trimmed = clipboardString.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("magnet:") || trimmed.hasPrefix("http://")
                    || trimmed.hasPrefix("https://") || trimmed.hasPrefix("thunder://")
                    || trimmed.hasPrefix("ed2k://")
                {
                    urls = trimmed
                }
            }

            // Using a slightly longer delay and ensuring focused value is set
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                isFieldFocused = true
            }
        }
    }

    private func selectTorrentFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "torrent")!]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            selectedTorrentPath = panel.url?.path
        }
    }

    private func selectDownloadFolder() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if !downloadPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: downloadPath)
        }
        if panel.runModal() == .OK {
            downloadPath = panel.url?.path ?? downloadPath
        }
    }

    private func submitTasks() {
        let trimmedDir = downloadPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetDir = trimmedDir.isEmpty ? nil : trimmedDir

        if let torrentPath = selectedTorrentPath {
            taskStore.addTorrent(at: torrentPath, dir: targetDir)
        }

        let urlList = urls.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if !urlList.isEmpty {
            taskStore.addUri(urlList, dir: targetDir)
        }

        dismiss()
    }
}
