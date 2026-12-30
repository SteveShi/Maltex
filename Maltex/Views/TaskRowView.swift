import SwiftUI

struct TaskRowView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.backgroundProminence) private var backgroundProminence

    let task: DownloadTask
    let onTogglePauseResume: () -> Void
    let onRevealInFinder: (URL) -> Void

    @State private var isHovered = false

    private var isProminentSelection: Bool {
        backgroundProminence == .increased
    }

    private var revealURL: URL? {
        task.revealURL()
    }

    private var badgeFillColor: Color {
        if isProminentSelection {
            return Color.white.opacity(0.20)
        }
        return task.statusColor.opacity(colorScheme == .dark ? 0.22 : 0.12)
    }

    private var badgeIconColor: Color {
        isProminentSelection ? .white : task.statusColor
    }

    private var showsStatusPill: Bool {
        task.status != .active || task.isSeeding
    }

    var body: some View {
        HStack(spacing: 12) {
            TaskTypeBadge(
                systemImage: task.statusIconName,
                fillColor: badgeFillColor,
                iconColor: badgeIconColor,
                size: 34,
                cornerRadius: 8,
                iconFontSize: 15
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(task.displayName)
                        .font(.system(.body, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 8)

                    if showsStatusPill {
                        TaskStatusPill(
                            title: task.localizedDisplayStatusName,
                            tint: task.statusColor,
                            isProminentSelection: isProminentSelection
                        )
                    }

                    Text(task.progressPercentageText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }

                TaskProgressBar(
                    progress: task.progressFraction,
                    tint: task.statusColor,
                    isProminentSelection: isProminentSelection
                )

                metadataRow
            }

            if isHovered {
                hoverActions
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }

    private var metadataRow: some View {
        HStack(spacing: 10) {
            if task.status == .error, let errorDesc = task.localizedErrorDescription {
                Label(errorDesc, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(isProminentSelection ? Color.white : Color.red)
                    .lineLimit(1)
            } else if let mediaSummary = task.mediaProgressSummary {
                Text(mediaSummary)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
            } else {
                Text(
                    "\(ByteCountFormatterUtil.string(fromByteCount: task.completedLength)) / \(ByteCountFormatterUtil.string(fromByteCount: task.totalLength))"
                )
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .layoutPriority(1)
            }

            Spacer(minLength: 8)

            if task.status == .active && !task.isSeeding {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        if let remaining = task.remainingSeconds {
                            Label(
                                DurationFormatterUtil.string(fromSeconds: remaining),
                                systemImage: "clock"
                            )
                            .foregroundStyle(.secondary)
                        }

                        if task.connections > 0 {
                            Label("\(task.connections)", systemImage: "point.3.connected.trianglepath.dotted")
                                .foregroundStyle(.secondary)
                        }

                        speedLabel(
                            bytesPerSecond: task.downloadSpeed,
                            systemImage: "arrow.down",
                            activeColor: .primary
                        )
                    }

                    HStack(spacing: 8) {
                        if let remaining = task.remainingSeconds {
                            Label(
                                DurationFormatterUtil.string(fromSeconds: remaining),
                                systemImage: "clock"
                            )
                            .foregroundStyle(.secondary)
                        }

                        speedLabel(
                            bytesPerSecond: task.downloadSpeed,
                            systemImage: "arrow.down",
                            activeColor: .primary
                        )
                    }

                    speedLabel(
                        bytesPerSecond: task.downloadSpeed,
                        systemImage: "arrow.down",
                        activeColor: .primary
                    )
                }
            } else if task.isSeeding {
                speedLabel(
                    bytesPerSecond: task.uploadSpeed,
                    systemImage: "arrow.up",
                    activeColor: .green
                )
                .layoutPriority(1)
            } else if task.isDownloadComplete, let completedDate = task.completedDate {
                Text(DateTimeFormatterUtil.string(from: completedDate))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .font(.caption)
        .monospacedDigit()
    }

    private func speedLabel(bytesPerSecond: Int64, systemImage: String, activeColor: Color) -> some View {
        Label(
            "\(ByteCountFormatterUtil.string(fromByteCount: bytesPerSecond))/s",
            systemImage: systemImage
        )
        .foregroundStyle(isProminentSelection ? Color.white : activeColor)
        .fixedSize()
    }

    private var hoverActions: some View {
        HStack(spacing: 4) {
            if !task.isDownloadComplete {
                RowActionButton(
                    systemImage: task.status == .active ? "pause.fill" : "play.fill",
                    helpText: task.status == .active
                        ? String(localized: "暂停")
                        : String(localized: "开始"),
                    isProminentSelection: isProminentSelection,
                    action: onTogglePauseResume
                )
            }

            if let url = revealURL {
                RowActionButton(
                    systemImage: "folder",
                    helpText: String(localized: "在 Finder 中显示"),
                    isProminentSelection: isProminentSelection
                ) {
                    onRevealInFinder(url)
                }
            }
        }
    }
}

struct TaskTypeBadge: View {
    let systemImage: String
    let fillColor: Color
    let iconColor: Color
    let size: CGFloat
    let cornerRadius: CGFloat
    let iconFontSize: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(fillColor)
                .frame(width: size, height: size)

            Image(systemName: systemImage)
                .font(.system(size: iconFontSize, weight: .semibold))
                .foregroundStyle(iconColor)
        }
    }
}

struct TaskProgressBar: View {
    @Environment(\.colorScheme) private var colorScheme

    let progress: Double
    let tint: Color
    var height: CGFloat = 4.5
    var isProminentSelection: Bool = false

    private var trackColor: Color {
        if isProminentSelection {
            return Color.white.opacity(0.28)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09)
    }

    private var fillColor: Color {
        isProminentSelection ? Color.white : tint
    }

    var body: some View {
        GeometryReader { proxy in
            let clamped = min(max(progress, 0.0), 1.0)
            let fillWidth = max(0, proxy.size.width * clamped)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)

                if fillWidth > 0 {
                    Capsule()
                        .fill(fillColor)
                        .frame(width: fillWidth)
                }
            }
        }
        .frame(height: height)
        .accessibilityValue(Text("\(Int((min(max(progress, 0.0), 1.0) * 100).rounded()))%"))
    }
}

struct TaskStatusPill: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let tint: Color
    var isProminentSelection: Bool = false

    private var background: Color {
        if isProminentSelection {
            return Color.white.opacity(0.22)
        }
        return tint.opacity(colorScheme == .dark ? 0.22 : 0.12)
    }

    private var foreground: Color {
        isProminentSelection ? .white : tint
    }

    var body: some View {
        Text(title)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(background))
            .fixedSize()
    }
}

private struct RowActionButton: View {
    let systemImage: String
    let helpText: String
    let isProminentSelection: Bool
    let action: () -> Void

    @State private var isButtonHovered = false

    private var backgroundFill: Color {
        guard isButtonHovered else { return .clear }
        return isProminentSelection
            ? Color.white.opacity(0.22)
            : Color.primary.opacity(0.08)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isProminentSelection ? Color.white : Color.secondary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(backgroundFill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { isButtonHovered = $0 }
    }
}
