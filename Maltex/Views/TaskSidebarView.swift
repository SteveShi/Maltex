import SwiftUI

struct TaskSidebarView: View {
    @Binding var selection: TaskFilter?
    let tasks: [DownloadTask]
    let engineStatus: EngineConnectionStatus
    let onRestartEngine: () -> Void

    var body: some View {
        List(selection: $selection) {
            Section("传输中") {
                ForEach(TaskFilter.transferFilters) { filter in
                    SidebarFilterRow(filter: filter, count: filter.count(in: tasks))
                        .tag(filter)
                }
            }

            Section("记录") {
                ForEach(TaskFilter.recordFilters) { filter in
                    SidebarFilterRow(filter: filter, count: filter.count(in: tasks))
                        .tag(filter)
                }
            }
        }
        .listStyle(.sidebar)
        .maltexSoftScrollEdgeEffect(for: [.top, .bottom])
        .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SidebarEngineStatusFooter(
                status: engineStatus,
                onRestart: onRestartEngine
            )
        }
    }
}

enum EngineConnectionStatus: Equatable {
    case normal
    case connecting
    case error

    var color: Color {
        switch self {
        case .normal: return .green
        case .connecting: return .orange
        case .error: return .red
        }
    }

    var localizedText: LocalizedStringKey {
        switch self {
        case .normal: return "内核正常"
        case .connecting: return "正在连接"
        case .error: return "内核错误"
        }
    }
}

private struct SidebarFilterRow: View {
    let filter: TaskFilter
    let count: Int

    var body: some View {
        Label(filter.localizedTitle, systemImage: filter.systemImage)
            .badge(count)
    }
}

private struct SidebarEngineStatusFooter: View {
    let status: EngineConnectionStatus
    let onRestart: () -> Void

    var body: some View {
        if #available(macOS 26.0, *) {
            floatingGlassCapsule
        } else {
            legacyFooter
        }
    }

    private var legacyFooter: some View {
        VStack(spacing: 0) {
            Divider()

            HStack(spacing: 7) {
                statusIndicator

                Text(status.localizedText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if status == .error {
                    restartButton
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 28)
        }
    }

    private var statusIndicator: some View {
        Circle()
            .fill(status.color)
            .frame(width: 7, height: 7)
    }

    private var restartButton: some View {
        Button(action: onRestart) {
            Image(systemName: "arrow.clockwise")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help(Text("重启内核"))
    }

    @available(macOS 26.0, *)
    private var floatingGlassCapsule: some View {
        let statusGlass: Glass = status == .error
            ? .regular.tint(.red.opacity(0.18))
            : .regular

        return GlassGroupContainer(spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 7) {
                    statusIndicator

                    Text(status.localizedText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassEffect(statusGlass, in: .capsule)

                if status == .error {
                    restartButton
                        .padding(6)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .padding(.top, 4)
    }
}
