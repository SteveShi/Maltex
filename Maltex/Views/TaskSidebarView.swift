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
        VStack(spacing: 0) {
            Divider()

            HStack(spacing: 7) {
                Circle()
                    .fill(status.color)
                    .frame(width: 7, height: 7)

                Text(status.localizedText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if status == .error {
                    Button(action: onRestart) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(Text("重启内核"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 28)
        }
    }
}
