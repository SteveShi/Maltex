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
                    Text("欢迎使用 Maltex 1.2.4")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("全面升级的任务检查器，BT 节点、分块与文件选择一览无余")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "person.2.fill",
                    color: .accentColor,
                    title: "实时客户端与连接监控",
                    description: "新增 BT 已连接客户端列表，自动识别常见客户端与版本，实时查看地址、做种/阻塞状态、拥有进度与上下行速率。"
                )

                WhatsNewFeatureRow(
                    icon: "square.grid.3x2.fill",
                    color: .blue,
                    title: "完整 BT 信息与分块可视化",
                    description: "在概览页新增分块进度热力条、已上传量、分享率、Info Hash、种子元数据以及可折叠的 Tracker 列表。"
                )

                WhatsNewFeatureRow(
                    icon: "checklist",
                    color: .green,
                    title: "侧边栏直接勾选 BT 文件",
                    description: "下载中、等待中或暂停中的多文件种子均可在检查器内搜索、筛选并动态调整勾选文件，一键应用生效。"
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
