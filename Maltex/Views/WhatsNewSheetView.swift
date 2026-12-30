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
                    Text("欢迎使用 Maltex 1.2.6")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("纯 Apple Silicon 双内核升级、128 线程与外观模式切换")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 8)

            // Features List
            VStack(spacing: 18) {
                WhatsNewFeatureRow(
                    icon: "bolt.horizontal.circle.fill",
                    color: .accentColor,
                    title: "aria2-next v3.1.5 与双内核严格隔离",
                    description: "升级实验内核至重写核心 v3.1.5，接入移动下载目录、单 GID 磁力选文件、BT 单文件优先级/重汇报/重校验与原生 HLS/DASH 媒体下载，并基于运行时探测严格隔离双内核参数与设置。"
                )

                WhatsNewFeatureRow(
                    icon: "cpu.fill",
                    color: .blue,
                    title: "纯 Apple Silicon 与 128 线程解锁",
                    description: "全面聚焦 Apple Silicon（arm64），从源码重编零第三方依赖的 aria2c 1.37.0 并将单服务器最大连接数解锁至 128，双内核一致支持。"
                )

                WhatsNewFeatureRow(
                    icon: "circle.lefthalf.filled",
                    color: .green,
                    title: "深色与浅色外观模式切换",
                    description: "在「常规设置」新增「跟随系统 / 浅色 / 深色」即时切换，并优化设置卡片在浅色模式下的层次与可读性。"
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
