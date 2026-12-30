import XCTest
@testable import Maltex

/// 测试 SettingsStore 默认值
final class SettingsStoreTests: XCTestCase {
    private let defaultsKeys = [
        "maxConcurrentDownloads",
        "maxConnectionPerServer",
        "downloadPath",
        "launchAtLogin",
        "autoResumeTasks",
        "notificationEnabled",
        "showSpeedInDock",
        "appearanceMode",
        "rpcHost",
        "rpcPort",
        "rpcSecret",
        "rpcSSL",
        "rpcListenAll",
        "rpcAllowOriginAll",
        "aria2BinarySource",
        "aria2StartOnLaunch",
        "customAria2Path",
        "maxOverallDownloadLimit",
        "maxOverallUploadLimit",
        "minSplitSize",
        "maxTries",
        "retryWait",
        "timeout",
        "connectTimeout",
        "diskCache",
        "saveSessionInterval",
        "maxDownloadResult",
        "fileAllocation",
        "continueDownloads",
        "autoFileRenaming",
        "allowOverwrite",
        "checkCertificate",
        "contentDispositionDefaultUTF8",
        "userAgent",
        "referer",
        "extraAria2Arguments",
        "proxyEnabled",
        "proxyHost",
        "proxyPort",
        "proxyUser",
        "proxyPass",
        "trackerServers",
        "btPort",
        "dhtPort",
        "btSaveMetadata",
        "detachShareOnly",
        "btAutoStart",
        "btForceEncryption",
        "btMaxPeers",
        "btRequestPeerSpeedLimit",
        "seedRatio",
        "seedTime",
        "selectedTrackerSourceURLs",
        "customTrackerSourceURLs",
        "autoSyncTracker",
        "lastTrackerSyncTime",
    ]
    private var savedDefaults: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        savedDefaults = defaultsKeys.reduce(into: [:]) { result, key in
            result[key] = UserDefaults.standard.object(forKey: key)
        }
        resetDefaults()
    }

    override func tearDown() {
        restoreDefaults()
        savedDefaults = [:]
        super.tearDown()
    }

    private func resetDefaults() {
        for key in defaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private func restoreDefaults() {
        resetDefaults()
        for (key, value) in savedDefaults {
            UserDefaults.standard.set(value, forKey: key)
        }
    }

    func testDefaultValues() {
        let settings = SettingsStore()

        XCTAssertEqual(settings.maxConcurrentDownloads, 5)
        XCTAssertEqual(settings.maxConnectionPerServer, 16)
        XCTAssertFalse(settings.downloadPath.isEmpty, "默认下载路径不应为空")
        XCTAssertEqual(settings.rpcPort, 16800)
        XCTAssertEqual(settings.rpcSecret, "")
        XCTAssertEqual(settings.rpcHost, "127.0.0.1")
        XCTAssertEqual(settings.aria2BinarySource, .bundled)
        XCTAssertTrue(settings.aria2StartOnLaunch)
        XCTAssertEqual(settings.maxOverallDownloadLimit, "0")
        XCTAssertEqual(settings.maxOverallUploadLimit, "0")
        XCTAssertFalse(settings.proxyEnabled)
        XCTAssertTrue(settings.notificationEnabled)
        XCTAssertEqual(settings.appearanceMode, .system)
    }

    func testDefaultTrackers() {
        XCTAssertFalse(SettingsStore.defaultTrackers.isEmpty)
        // 确保默认 tracker 列表包含多个条目
        let trackers = SettingsStore.defaultTrackers.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        XCTAssertGreaterThan(trackers.count, 5, "应包含多个默认 tracker")
    }

    func testBTDefaults() {
        let settings = SettingsStore()

        XCTAssertEqual(settings.btPort, 6881)
        XCTAssertEqual(settings.dhtPort, 6882)
        XCTAssertFalse(settings.btSaveMetadata)
        XCTAssertTrue(settings.btAutoStart)
        XCTAssertFalse(settings.btForceEncryption)
        XCTAssertFalse(settings.detachShareOnly)
    }

    func testAppearanceModePersistence() {
        let settings = SettingsStore()

        XCTAssertEqual(settings.appearanceMode, .system)

        for mode in SettingsStore.AppearanceMode.allCases {
            settings.appearanceMode = mode
            XCTAssertEqual(settings.appearanceMode, mode)
            XCTAssertEqual(UserDefaults.standard.string(forKey: "appearanceMode"), mode.rawValue)

            // 新建实例应读取已持久化的值
            XCTAssertEqual(SettingsStore().appearanceMode, mode)
        }
    }

    func testAppearanceModeInvalidRawValueFallsBackToSystem() {
        UserDefaults.standard.set("neon", forKey: "appearanceMode")

        let settings = SettingsStore()
        XCTAssertEqual(settings.appearanceMode, .system)
    }

    func testAppearanceModeMappings() {
        XCTAssertNil(SettingsStore.AppearanceMode.system.preferredColorScheme)
        XCTAssertEqual(SettingsStore.AppearanceMode.light.preferredColorScheme, .light)
        XCTAssertEqual(SettingsStore.AppearanceMode.dark.preferredColorScheme, .dark)

        XCTAssertNil(SettingsStore.AppearanceMode.system.nsAppearance)
        XCTAssertEqual(SettingsStore.AppearanceMode.light.nsAppearance?.name, .aqua)
        XCTAssertEqual(SettingsStore.AppearanceMode.dark.nsAppearance?.name, .darkAqua)

        let encoded = try? JSONEncoder().encode(SettingsStore.AppearanceMode.dark)
        let decoded = encoded.flatMap { try? JSONDecoder().decode(SettingsStore.AppearanceMode.self, from: $0) }
        XCTAssertEqual(decoded, .dark)
    }

    func testAria2AdvancedDefaults() {
        let settings = SettingsStore()

        XCTAssertEqual(settings.minSplitSize, 20)
        XCTAssertEqual(settings.maxTries, 5)
        XCTAssertEqual(settings.retryWait, 5)
        XCTAssertEqual(settings.timeout, 60)
        XCTAssertEqual(settings.connectTimeout, 30)
        XCTAssertEqual(settings.diskCache, 16)
        XCTAssertEqual(settings.fileAllocation, "prealloc")
        XCTAssertTrue(settings.continueDownloads)
        XCTAssertTrue(settings.autoFileRenaming)
        XCTAssertTrue(settings.checkCertificate)
        XCTAssertFalse(settings.allowOverwrite)
    }
}
