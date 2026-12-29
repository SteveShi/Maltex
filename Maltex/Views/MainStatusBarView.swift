import SwiftUI

struct MainStatusBarView: View {
    let visibleCount: Int
    let selectedCount: Int
    let downloadSpeed: Int64
    let uploadSpeed: Int64

    private var countSummary: String {
        if selectedCount > 0 {
            return String(
                format: String(localized: "已选 %lld / %lld 个任务"),
                Int64(selectedCount),
                Int64(visibleCount)
            )
        }
        return String(format: String(localized: "%lld 个任务"), Int64(visibleCount))
    }

    var body: some View {
        Group {
            if #available(macOS 26.0, *) {
                floatingGlassStatusCluster
            } else {
                legacyBarLayout
            }
        }
    }

    private var legacyBarLayout: some View {
        VStack(spacing: 0) {
            Divider()

            HStack(spacing: 12) {
                countLabel

                Spacer(minLength: 8)

                speedReadouts
            }
            .padding(.horizontal, 14)
            .frame(height: 28)
            .background(.bar)
        }
    }

    private var countLabel: some View {
        Text(countSummary)
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
    }

    private var speedReadouts: some View {
        HStack(spacing: 12) {
            SpeedReadout(
                systemImage: "arrow.down",
                bytesPerSecond: downloadSpeed,
                activeColor: .accentColor
            )

            SpeedReadout(
                systemImage: "arrow.up",
                bytesPerSecond: uploadSpeed,
                activeColor: .green
            )
        }
        .fixedSize()
    }

    /// 悬浮胶囊簇：状态信息是纯只读数据，故不带 interactive 反馈。
    @available(macOS 26.0, *)
    private var floatingGlassStatusCluster: some View {
        GlassGroupContainer(spacing: 10) {
            HStack(spacing: 12) {
                countLabel
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)

                Spacer(minLength: 8)

                speedReadouts
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .padding(.top, 4)
    }
}

private struct SpeedReadout: View {
    let systemImage: String
    let bytesPerSecond: Int64
    let activeColor: Color

    private var isActive: Bool {
        bytesPerSecond > 0
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isActive ? activeColor : .secondary)

            Text("\(ByteCountFormatterUtil.string(fromByteCount: bytesPerSecond))/s")
                .font(.caption)
                .foregroundStyle(isActive ? .primary : .secondary)
                .monospacedDigit()
        }
    }
}
