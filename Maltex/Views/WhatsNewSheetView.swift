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
                    Text("欢迎使用 Maltex 1.2.8")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("全新原生 macOS 系统设置风格、更清晰的分栏与对齐排版")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "sidebar.left",
                    color: .accentColor,
                    title: "全新单层侧边栏设置架构",
                    description: "告别顶部标签内嵌二级侧边栏，整合为「常规 / 下载 / 网络与代理 / BitTorrent / 引擎」五个无重复分类，高频设置一目了然。"
                )

                WhatsNewFeatureRow(
                    icon: "slider.horizontal.3",
                    color: .blue,
                    title: "原生分组表单与像素级对齐",
                    description: "全面采用 macOS 原生分组表单，统一开关样式、下拉菜单贴右对齐、数值与单位等宽列齐平，并移除端口数字千分位逗号。"
                )

                WhatsNewFeatureRow(
                    icon: "antenna.radiowaves.left.and.right",
                    color: .orange,
                    title: "更紧凑的 Tracker 管理与统一重启栏",
                    description: "将预设 Tracker 源收纳入可折叠双列网格，并在涉及引擎参数的页面底部提供统一的「应用并重启内核」操作条。"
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
