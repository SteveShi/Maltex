import SwiftUI
import AppKit

extension Notification.Name {
    static let maltexOpenFileURL = Notification.Name("maltex.openFileURL")
    static let maltexShowWhatsNew = Notification.Name("maltex.showWhatsNew")
    static let maltexToggleInspector = Notification.Name("maltex.toggleInspector")
    static let maltexNewTask = Notification.Name("maltex.newTask")
    static let maltexRefreshTasks = Notification.Name("maltex.refreshTasks")
}

class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let stored = UserDefaults.standard.string(forKey: "appearanceMode")
        let mode = stored.flatMap(SettingsStore.AppearanceMode.init(rawValue:)) ?? .system
        NSApp?.appearance = mode.nsAppearance
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        print("[App] Application will terminate, stopping engine...")
        EngineManager.shared.stop()
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        NotificationCenter.default.post(name: .maltexOpenFileURL, object: url)
        return true
    }

    func application(_ application: NSApplication, openFiles filenames: [String]) {
        for filename in filenames {
            let url = URL(fileURLWithPath: filename)
            NotificationCenter.default.post(name: .maltexOpenFileURL, object: url)
        }
        application.reply(toOpenOrPrint: .success)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
                return true
            }
        }
        return true
    }
}

@main
struct MaltexApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var taskStore: TaskStore
    @StateObject private var settingsStore: SettingsStore
    @StateObject private var updater = Updater()
    @State private var didRunLaunchTasks = false
    private let dockSpeedController = DockSpeedController()
    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Isolated defaults suite used while running unit tests so the test host never
    /// reads or writes the user's real `~/Library/Preferences/app.maltex.native.plist`.
    private static let unitTestDefaultsSuiteName = "app.maltex.native.unit-tests-host"

    init() {
        let taskStore = TaskStore()
        let settingsStore: SettingsStore
        if Self.isRunningUnitTests {
            let defaults =
                UserDefaults(suiteName: Self.unitTestDefaultsSuiteName) ?? .standard
            settingsStore = SettingsStore(defaults: defaults)
        } else {
            settingsStore = SettingsStore()
        }
        _taskStore = StateObject(wrappedValue: taskStore)
        _settingsStore = StateObject(wrappedValue: settingsStore)

        if !Self.isRunningUnitTests {
            dockSpeedController.setup(taskStore: taskStore, settingsStore: settingsStore)
        }
    }

    var body: some Scene {
        Window("Maltex", id: "main") {
            MainView()
                .environmentObject(taskStore)
                .environmentObject(settingsStore)
                .environment(\.locale, settingsStore.appLanguage.locale)
                .handlesExternalEvents(preferring: ["main", "*"], allowing: ["main", "*"])
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: .maltexOpenFileURL)) { notification in
                    if let url = notification.object as? URL {
                        handleIncomingURL(url)
                    }
                }
                .onWindow { window in
                    guard let window = window else { return }
                    window.minSize = NSSize(width: 850, height: 520)
                }
                .task {
                    guard !Self.isRunningUnitTests, !didRunLaunchTasks else { return }
                    didRunLaunchTasks = true
                    await taskStore.startEngineOnLaunchIfNeeded(settings: settingsStore)
                    await autoSyncTrackersOnLaunch()
                }
                .onAppear {
                    applyAppearance(settingsStore.appearanceMode)
                }
                .onChange(of: settingsStore.appearanceMode) { _, newMode in
                    applyAppearance(newMode)
                }
        }
        .defaultSize(width: 1020, height: 640)
        .handlesExternalEvents(matching: ["main", "*"])
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .newItem) {
                Button(String(localized: "新建任务")) {
                    NotificationCenter.default.post(name: .maltexNewTask, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(after: .appInfo) {
                Button(LocalizedStringKey("Check for Updates...")) {
                    updater.checkForUpdates()
                }
                .disabled(!updater.canCheckForUpdates)
            }
            CommandGroup(replacing: .help) {
                Button(LocalizedStringKey("新功能介绍...")) {
                    NotificationCenter.default.post(name: .maltexShowWhatsNew, object: nil)
                }
            }
            CommandGroup(after: .windowList) {
                Button(String(localized: "刷新列表")) {
                    NotificationCenter.default.post(name: .maltexRefreshTasks, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)

                Button(String(localized: "显示任务详情")) {
                    NotificationCenter.default.post(name: .maltexToggleInspector, object: nil)
                }
                .keyboardShortcut("i", modifiers: .command)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(settingsStore)
                .environmentObject(taskStore)
                .environment(\.locale, settingsStore.appLanguage.locale)
                .onAppear {
                    applyAppearance(settingsStore.appearanceMode)
                }
                .onChange(of: settingsStore.appearanceMode) { _, newMode in
                    applyAppearance(newMode)
                }
        }

        MaltexMenuBar(taskStore: taskStore, settingsStore: settingsStore)
    }

    @MainActor
    private func applyAppearance(_ mode: SettingsStore.AppearanceMode) {
        guard !Self.isRunningUnitTests else { return }
        NSApp?.appearance = mode.nsAppearance
    }

    private func autoSyncTrackersOnLaunch() async {
        guard settingsStore.autoSyncTracker else { return }
        let sourceURLs = settingsStore.selectedTrackerSourceURLs
        guard !sourceURLs.isEmpty else { return }

        // Wait a bit for the engine to fully start
        try? await Task.sleep(nanoseconds: 3_000_000_000)

        let service = TrackerService()
        let proxyHost = settingsStore.proxyEnabled ? settingsStore.proxyHost : nil
        let proxyPort = settingsStore.proxyEnabled ? settingsStore.proxyPort : nil

        let result = await service.fetchTrackers(
            from: sourceURLs,
            proxyHost: proxyHost,
            proxyPort: proxyPort
        )

        if result.hasData {
            let trackerServers = result.trackers.joined(separator: "\n")
            guard trackerServers != settingsStore.trackerServers else { return }

            settingsStore.trackerServers = trackerServers
            settingsStore.lastTrackerSyncTime = Date().timeIntervalSince1970
            if EngineManager.shared.isRunning {
                // Silently restart engine to apply new trackers.
                EngineManager.shared.restart(settings: settingsStore)
                taskStore.reconnectToConfiguredRPCAfterEngineRestart()
            }
            print("[App] Auto-synced \(result.trackers.count) trackers from \(sourceURLs.count) source(s)")
        }
    }

    private func handleIncomingURL(_ url: URL) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }

        let urlString = url.absoluteString
        var downloadURL: String = ""

        if url.isFileURL && url.pathExtension.lowercased() == "torrent" {
            taskStore.addTorrent(at: url.path)
            return
        }

        if urlString.hasPrefix("maltex://") {
            downloadURL = urlString.replacingOccurrences(of: "maltex://", with: "")
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                let queryItem = components.queryItems?.first(where: { $0.name == "url" })
            {
                downloadURL = queryItem.value ?? downloadURL
            }
        } else if urlString.hasPrefix("magnet:")
            || urlString.hasPrefix("thunder:")
            || urlString.hasPrefix("ed2k:")
            || urlString.hasPrefix("http://")
            || urlString.hasPrefix("https://")
        {
            downloadURL = urlString
        }

        if !downloadURL.isEmpty {
            taskStore.addUri([downloadURL])
        }
    }
}

struct WindowAccessor: NSViewRepresentable {
    let callback: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            self.callback(view?.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension View {
    func onWindow(callback: @escaping (NSWindow?) -> Void) -> some View {
        background(WindowAccessor(callback: callback))
    }
}
