import AppKit
import SwiftUI

struct DownloadSettingsPane: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var taskStore: TaskStore

    private var isAria2NextSelected: Bool {
        SettingsEngineContext.isAria2NextSelected(settings: settings, taskStore: taskStore)
    }

    var body: some View {
        Form {
            Section("下载目录") {
                LabeledContent("默认下载路径") {
                    HStack(spacing: 8) {
                        TextField("", text: $settings.downloadPath)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: 300)
                        Button("选择...", action: chooseDownloadDirectory)
                            .buttonStyle(.bordered)
                    }
                }
            }

            Section("任务并发") {
                SettingsNumberRow(
                    "最大并发任务数",
                    subtitle: "同时下载的任务数量",
                    value: $settings.maxConcurrentDownloads,
                    range: 1...10
                )

                SettingsNumberRow(
                    "单服务器连接数",
                    subtitle: "每个服务器开启的最大线程数（最高 128）",
                    value: $settings.maxConnectionPerServer,
                    range: 1...128
                )

                SettingsNumberRow(
                    "最小分片大小",
                    value: $settings.minSplitSize,
                    unit: "MB"
                )
            }

            Section {
                speedLimitRow("上限下载网速", text: $settings.maxOverallDownloadLimit)
                speedLimitRow("上限上传网速", text: $settings.maxOverallUploadLimit)
            } header: {
                Text("速度限制")
            } footer: {
                Text(SettingsEngineContext.speedLimitDescription(isAria2Next: isAria2NextSelected))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("文件与会话") {
                LabeledContent("文件分配") {
                    Picker("", selection: $settings.fileAllocation) {
                        Text("none").tag("none")
                        Text("prealloc").tag("prealloc")
                        Text("trunc").tag("trunc")
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                if !isAria2NextSelected {
                    SettingsNumberRow("磁盘缓存", value: $settings.diskCache, unit: "MB")
                }

                SettingsNumberRow("保存会话间隔", value: $settings.saveSessionInterval, unit: "秒")
                SettingsNumberRow("最大下载结果", value: $settings.maxDownloadResult, unit: "项")

                Toggle("断点续传", isOn: $settings.continueDownloads)
                Toggle("自动重命名", isOn: $settings.autoFileRenaming)
                Toggle("允许覆盖文件", isOn: $settings.allowOverwrite)

                if !isAria2NextSelected {
                    Toggle("Content-Disposition UTF-8", isOn: $settings.contentDispositionDefaultUTF8)
                }
            }
        }
        .formStyle(.grouped)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
    }

    private func speedLimitRow(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField("0", text: text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: SettingsNumberRow.totalControlWidth)
        }
    }

    private func chooseDownloadDirectory() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let path = panel.url?.path {
            settings.downloadPath = path
        }
    }
}
