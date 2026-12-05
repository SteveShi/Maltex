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
                    Text("欢迎使用 Maltex 1.2.3")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("全新原生主界面，浅色与深色模式清晰可读")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "macwindow",
                    color: .accentColor,
                    title: "原生 macOS 主界面与明暗适配",
                    description: "采用系统原生侧栏、列表与分层语义表面，浅色与深色模式下对比度更清晰，告别透底发灰。"
                )

                WhatsNewFeatureRow(
                    icon: "sidebar.right",
                    color: .blue,
                    title: "按需开关的系统检查器",
                    description: "单击任务只选中不再弹窗打扰，通过工具栏按钮、⌘I 或双击按需展开，支持单选详情与多选汇总。"
                )

                WhatsNewFeatureRow(
                    icon: "magnifyingglass",
                    color: .green,
                    title: "搜索、快捷操作与实时速率栏",
                    description: "新增工具栏搜索、侧栏分类计数、任务行悬浮快捷操作（含访达定位）以及底部实时上下行速率汇总。"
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
            .buttonStyle(.borderedProminent)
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
