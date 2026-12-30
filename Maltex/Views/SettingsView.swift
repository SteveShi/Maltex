import SwiftUI

enum SettingsCategory: String, CaseIterable, Identifiable {
    case general
    case downloads
    case network
    case bittorrent
    case engine

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "常规"
        case .downloads: "下载"
        case .network: "网络与代理"
        case .bittorrent: "BitTorrent"
        case .engine: "引擎"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape.fill"
        case .downloads: "arrow.down.circle.fill"
        case .network: "network"
        case .bittorrent: "antenna.radiowaves.left.and.right"
        case .engine: "server.rack"
        }
    }

    var iconColor: Color {
        switch self {
        case .general: .gray
        case .downloads: .blue
        case .network: .cyan
        case .bittorrent: .orange
        case .engine: .indigo
        }
    }

    var requiresEngineRestart: Bool {
        self != .general
    }
}

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var taskStore: TaskStore
    @State private var selectedCategory: SettingsCategory? = .general
    @State private var showRestartPrompt = false

    private var activeCategory: SettingsCategory {
        selectedCategory ?? .general
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(SettingsCategory.allCases, selection: $selectedCategory) { category in
                HStack(spacing: 10) {
                    SettingsSidebarIcon(
                        systemImage: category.systemImage,
                        color: category.iconColor
                    )
                    Text(category.title)
                        .font(.system(size: 13))
                }
                .padding(.vertical, 2)
                .tag(category)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 184, ideal: 196, max: 220)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detailPane(for: activeCategory)
                .navigationTitle(activeCategory.title)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if activeCategory.requiresEngineRestart {
                        VStack(spacing: 0) {
                            Divider()
                            HStack(spacing: 12) {
                                Text("这些设置需要重启 Aria2 内核后生效。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    showRestartPrompt = true
                                } label: {
                                    Label("应用并重启内核", systemImage: "arrow.clockwise")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(.bar)
                        }
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(
            minWidth: 700,
            idealWidth: 780,
            maxWidth: 960,
            minHeight: 480,
            idealHeight: 560,
            maxHeight: 740
        )
        .alert("应用 Aria2 设置", isPresented: $showRestartPrompt) {
            Button(String(localized: "立即重启")) {
                restartEngine()
            }
            Button(String(localized: "稍后"), role: .cancel) {}
        } message: {
            Text("这些设置需要重启 Aria2 内核后生效。")
        }
    }

    @ViewBuilder
    private func detailPane(for category: SettingsCategory) -> some View {
        switch category {
        case .general:
            GeneralSettingsPane()
        case .downloads:
            DownloadSettingsPane()
        case .network:
            NetworkSettingsPane()
        case .bittorrent:
            BitTorrentSettingsPane()
        case .engine:
            EngineSettingsPane()
        }
    }

    private func restartEngine() {
        EngineManager.shared.restart(settings: settings)
        taskStore.reconnectToConfiguredRPCAfterEngineRestart()
    }
}
