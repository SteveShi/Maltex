import SwiftUI
import AppKit

struct WhatsNewSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)

                VStack(spacing: 4) {
                    Text("欢迎使用 Maltex 1.2.7")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("应用内语言切换、BEP-15 UDP/HTTP Tracker 探测修复与测试隔离")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "globe",
                    color: .accentColor,
                    title: "应用内界面语言选择器",
                    description: "在「常规设置」新增「跟随系统 / 简体中文 / English」语言切换，主窗口、设置与菜单栏即时生效并同步应用偏好。"
                )

                WhatsNewFeatureRow(
                    icon: "antenna.radiowaves.left.and.right",
                    color: .blue,
                    title: "Tracker 探测全面升级（HTTP 与 UDP）",
                    description: "放行明文 HTTP Tracker 探测、新增 BEP-15 UDP 握手检测与 8 路并发探测，并在探测时复用代理配置，解决误报离线或未知的问题。"
                )

                WhatsNewFeatureRow(
                    icon: "checkmark.shield.fill",
                    color: .green,
                    title: "偏好存储与测试环境严格隔离",
                    description: "支持为 SettingsStore 注入独立 UserDefaults 域，彻底杜绝运行单元测试时污染本机代理与 RPC 端口配置。"
                )
            }
            .padding(.horizontal, 8)

            Spacer(minLength: 0)

            // Footer Button
            Button {
                dismiss()
            } label: {
                Text("开始使用")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .maltexGlassButtonStyle(prominent: true)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(28)
        .frame(width: 440, height: 460)
    }
}

private struct WhatsNewFeatureRow: View {
    let icon: String
    let color: Color
    let title: LocalizedStringKey
    let description: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .alignmentGuide(.top) { _ in 0 }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .fontWeight(.semibold)

                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}
