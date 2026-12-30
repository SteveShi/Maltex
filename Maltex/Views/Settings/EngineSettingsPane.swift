import AppKit
import SwiftUI

struct EngineSettingsPane: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var taskStore: TaskStore
    @StateObject private var engine = EngineManager.shared

    private var isAria2NextSelected: Bool {
        SettingsEngineContext.isAria2NextSelected(settings: settings, taskStore: taskStore)
    }

    private var binarySourceBinding: Binding<SettingsStore.Aria2BinarySource> {
        Binding(
            get: { settings.aria2BinarySource },
            set: { settings.aria2BinarySource = $0 }
        )
    }

    private var sourceSummary: LocalizedStringKey {
        switch settings.aria2BinarySource {
        case .bundled: "使用 Maltex 随附的 aria2c，所有启动参数均由本页控制。"
        case .bundledAria2Next: "使用 Maltex 随附的 aria2-next 实验内核，启动参数会按 Aria2 Next 兼容面生成。"
        case .commandLine: "使用 Homebrew 或系统路径中的 aria2c，仍由 Maltex 启动和停止。"
        case .custom: "使用指定路径的 aria2c，仍由 Maltex 启动和停止。"
        }
    }

    var body: some View {
        Form {
            Section("引擎状态") {
                LabeledContent("运行状态") {
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(engine.isRunning ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            Text(engine.isRunning ? "运行中" : "已停止")
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            Button(action: startEngine) {
                                Label("启动", systemImage: "play.fill")
                            }
                            .controlSize(.small)
                            .disabled(engine.isRunning)

                            Button(action: stopEngine) {
                                Label("停止", systemImage: "stop.fill")
                            }
                            .controlSize(.small)
                            .disabled(!engine.isRunning)

                            Button(action: restartEngine) {
                                Label("重启", systemImage: "arrow.clockwise")
                            }
                            .controlSize(.small)
                        }
                    }
                }

                if taskStore.isConnected && taskStore.engineCapabilities.isVerified {
                    LabeledContent("探测到内核版本") {
                        Text(taskStore.engineCapabilities.displayName)
                            .font(.system(.callout, design: .monospaced))
                    }

                    LabeledContent("内核能力") {
                        HStack(spacing: 6) {
                            if taskStore.engineCapabilities.isAria2Next {
                                if taskStore.engineCapabilities.supportsExperimentalLinks {
                                    InspectorTagPill(text: "ED2K", tint: .accentColor)
                                }
                                if taskStore.engineCapabilities.supportsMediaDownloads {
                                    InspectorTagPill(text: "HLS/DASH", tint: .purple)
                                }
                                if taskStore.engineCapabilities.supportsBtExtendedActions {
                                    InspectorTagPill(text: String(localized: "BT 扩展"), tint: .green)
                                }
                                if taskStore.engineCapabilities.supportsMoveDownload {
                                    InspectorTagPill(text: String(localized: "移动目录"), tint: .orange)
                                }
                            } else {
                                InspectorTagPill(text: String(localized: "标准兼容"), tint: .secondary)
                            }
                        }
                    }
                }

                LabeledContent("当前可执行文件") {
                    Text(
                        engine.activeBinaryPath.isEmpty
                            ? String(localized: "尚未启动") : engine.activeBinaryPath
                    )
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 320, alignment: .trailing)
                }

                if !engine.lastMessage.isEmpty {
                    LabeledContent("最近状态") {
                        Text(engine.lastMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                LabeledContent("内核来源") {
                    Picker("", selection: binarySourceBinding) {
                        ForEach(SettingsStore.Aria2BinarySource.allCases) { source in
                            Text(source.localizedName).tag(source)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }

                Toggle("随软件启动内核", isOn: $settings.aria2StartOnLaunch)

                if settings.aria2BinarySource == .custom {
                    LabeledContent("自定义路径") {
                        HStack(spacing: 8) {
                            TextField("/opt/homebrew/bin/aria2c", text: $settings.customAria2Path)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: 260)
                            Button("选择...", action: chooseCustomBinary)
                                .buttonStyle(.bordered)
                        }
                    }
                }
            } header: {
                Text("内核来源")
            } footer: {
                Text(sourceSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("RPC 设置") {
                LabeledContent("RPC 主机") {
                    TextField("127.0.0.1", text: $settings.rpcHost)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                        .frame(width: 200)
                }

                SettingsNumberRow("RPC 监听端口", value: $settings.rpcPort, fieldWidth: 96)

                LabeledContent {
                    SecureField("未设置", text: $settings.rpcSecret)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.leading)
                        .frame(width: 200)
                } label: {
                    SettingsFieldLabel("RPC 授权密钥", subtitle: "建议设置以增强安全性")
                }

                if !isAria2NextSelected {
                    Toggle(isOn: $settings.rpcSSL) {
                        SettingsFieldLabel(
                            "使用 HTTPS 连接",
                            subtitle: "仅在 Aria2 RPC 配置了 TLS 证书时启用"
                        )
                    }
                } else if settings.rpcSSL {
                    LabeledContent {
                        Button("关闭 HTTPS") {
                            settings.rpcSSL = false
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } label: {
                        SettingsFieldLabel(
                            "使用 HTTPS 连接",
                            subtitle: "aria2-next v3 已移除 RPC TLS，建议关闭"
                        )
                    }
                }

                Toggle("监听所有地址", isOn: $settings.rpcListenAll)
                Toggle("允许所有来源", isOn: $settings.rpcAllowOriginAll)
            }

            Section {
                TextEditor(text: $settings.extraAria2Arguments)
                    .font(.system(.caption, design: .monospaced))
                    .frame(height: 100)
                    .padding(4)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )
            } header: {
                Text("附加命令行参数")
            } footer: {
                Text(
                    isAria2NextSelected
                        ? "每行输入一个 aria2-next 参数，例如 --summary-interval=0"
                        : "每行输入一个 aria2c 参数，例如 --summary-interval=0"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
    }

    private func startEngine() {
        EngineManager.shared.start(settings: settings)
        taskStore.reconnectToConfiguredRPCAfterEngineRestart()
    }

    private func stopEngine() {
        EngineManager.shared.stop()
        taskStore.reconnectToConfiguredRPC()
    }

    private func restartEngine() {
        EngineManager.shared.restart(settings: settings)
        taskStore.reconnectToConfiguredRPCAfterEngineRestart()
    }

    private func chooseCustomBinary() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let path = panel.url?.path {
            settings.customAria2Path = path
        }
    }
}
