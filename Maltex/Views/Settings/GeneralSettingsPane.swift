import ServiceManagement
import SwiftUI

struct GeneralSettingsPane: View {
    @EnvironmentObject var settings: SettingsStore

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { settings.launchAtLogin },
            set: { updateLaunchAtLogin($0) }
        )
    }

    var body: some View {
        Form {
            Section("外观与语言") {
                LabeledContent("外观模式") {
                    Picker("", selection: $settings.appearanceMode) {
                        ForEach(SettingsStore.AppearanceMode.allCases) { mode in
                            Text(mode.localizedName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 210)
                }

                LabeledContent {
                    Picker("", selection: $settings.appLanguage) {
                        ForEach(SettingsStore.AppLanguage.allCases) { language in
                            Text(language.localizedName).tag(language)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                } label: {
                    SettingsFieldLabel("界面语言", subtitle: "部分系统菜单重启后生效")
                }

                LabeledContent("实时速度显示") {
                    Picker("", selection: $settings.speedDisplayMode) {
                        ForEach(SettingsStore.SpeedDisplayMode.allCases) { mode in
                            Text(mode.localizedName).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            Section("启动与通知") {
                Toggle("随系统启动", isOn: launchAtLoginBinding)
                Toggle("启动时自动开始未完成任务", isOn: $settings.autoResumeTasks)
                Toggle("下载完成后通知", isOn: $settings.notificationEnabled)
            }

            Section("关于与开源协议") {
                LabeledContent {
                    Link(
                        "查看许可证",
                        destination: URL(string: "https://github.com/SteveShi/Maltex/blob/main/LICENSE")!
                    )
                    .font(.callout)
                } label: {
                    SettingsFieldLabel("Maltex 软件许可", subtitle: "基于 MITNC-1.1 协议发布")
                }

                LabeledContent {
                    HStack(spacing: 8) {
                        Link("Aria2 源码", destination: URL(string: "https://github.com/aria2/aria2")!)
                        Text("•")
                            .foregroundStyle(.secondary)
                        Link(
                            "GPLv2 协议",
                            destination: URL(string: "https://www.gnu.org/licenses/old-licenses/gpl-2.0.html")!
                        )
                    }
                    .font(.callout)
                } label: {
                    SettingsFieldLabel("Aria2 下载引擎", subtitle: "内置可执行引擎，基于 GPL v2.0 协议分发")
                }
            }
        }
        .formStyle(.grouped)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        settings.launchAtLogin = enabled
        let service = SMAppService.mainApp
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            print("[Settings] Failed to update login item: \(error)")
        }
    }
}
