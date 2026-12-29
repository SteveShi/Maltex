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
                    Text("欢迎使用 Maltex 1.2.5")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("全面接入 macOS 26 原生 Liquid Glass 液态玻璃体验")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "square.stack.3d.up.fill",
                    color: .accentColor,
                    title: "原生液态玻璃工具栏与控件",
                    description: "主窗口工具栏按功能语义分组为独立 Liquid Glass 胶囊，检查器、菜单栏与弹窗操作按钮全面采用原生玻璃按钮样式。"
                )

                WhatsNewFeatureRow(
                    icon: "dock.rectangle",
                    color: .blue,
                    title: "悬浮状态胶囊与边缘过渡",
                    description: "主窗口底部状态栏与侧边栏引擎状态升级为悬浮 Liquid Glass 胶囊，列表与滚动区域新增柔和边缘过渡。"
                )

                WhatsNewFeatureRow(
                    icon: "slider.horizontal.3",
                    color: .green,
                    title: "原生窗口材质与向下兼容",
                    description: "在 macOS 26 上移除旧版 HUD 透底覆盖以呈现原生设置与弹窗材质，同时完整保留 macOS 14–15 兼容体验。"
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
