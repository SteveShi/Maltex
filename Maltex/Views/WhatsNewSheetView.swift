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
                    Text("欢迎使用 Maltex 1.2.9")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("补齐检查器英文翻译、更新脱敏界面文档与许可声明")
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
                    title: "完善任务检查器英文翻译",
                    description: "补齐概览页中「剩余时间」与「添加时间」缺失的英文词条，消除英文界面下的中英混排。"
                )

                WhatsNewFeatureRow(
                    icon: "photo.on.rectangle.angled",
                    color: .blue,
                    title: "焕新中英文 README 与实机截图",
                    description: "补充深浅色模式、任务检查器、引擎与 BitTorrent 设置的中英文脱敏界面预览，并同步 v1.2.x 全部新特性与快捷键。"
                )

                WhatsNewFeatureRow(
                    icon: "doc.text",
                    color: .orange,
                    title: "修正协议与依赖说明",
                    description: "统一 README 与致谢声明中的 MITNC-1.1 许可证信息，并更新直接与间接依赖清单。"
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
