import XCTest
@testable import Maltex

/// 测试 SettingsStore 默认值
final class SettingsStoreTests: XCTestCase {
    /// Fresh, per-test isolated defaults suite so tests never touch the shared app plist.
    private var suiteName = ""
    private var testDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "app.maltex.native.tests.\(UUID().uuidString)"
        testDefaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: suiteName)
        testDefaults = nil
        suiteName = ""
        super.tearDown()
    }

    /// Builds a settings store backed by this test's isolated defaults suite.
    private func makeSettings() -> SettingsStore {
        SettingsStore(defaults: testDefaults)
    }

    func testDefaultValues() {
        let settings = makeSettings()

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
        XCTAssertEqual(settings.appLanguage, .system)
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
        let settings = makeSettings()

        XCTAssertEqual(settings.btPort, 6881)
        XCTAssertEqual(settings.dhtPort, 6882)
        XCTAssertFalse(settings.btSaveMetadata)
        XCTAssertTrue(settings.btAutoStart)
        XCTAssertFalse(settings.btForceEncryption)
        XCTAssertFalse(settings.detachShareOnly)
    }

    func testAppearanceModePersistence() {
        let settings = makeSettings()

        XCTAssertEqual(settings.appearanceMode, .system)

        for mode in SettingsStore.AppearanceMode.allCases {
            settings.appearanceMode = mode
            XCTAssertEqual(settings.appearanceMode, mode)
            XCTAssertEqual(testDefaults.string(forKey: "appearanceMode"), mode.rawValue)

            // 新建实例应读取已持久化的值
            XCTAssertEqual(makeSettings().appearanceMode, mode)
        }
    }

    func testAppearanceModeInvalidRawValueFallsBackToSystem() {
        testDefaults.set("neon", forKey: "appearanceMode")

        let settings = makeSettings()
        XCTAssertEqual(settings.appearanceMode, .system)
    }

    /// Regression test: an isolated store must never write to the shared standard defaults.
    func testIsolatedStoreDoesNotPolluteStandardUserDefaults() {
        // Capture any pre-existing values so we assert "unchanged", not "absent".
        let watchedKeys = [
            "proxyEnabled",
            "proxyHost",
            "proxyPort",
            "rpcPort",
            "customAria2Path",
            "appLanguage",
            "AppleLanguages",
        ]
        let before = watchedKeys.reduce(into: [String: Any]()) { result, key in
            result[key] = UserDefaults.standard.object(forKey: key)
        }

        let settings = makeSettings()
        settings.proxyEnabled = true
        settings.proxyHost = "127.0.0.1"
        settings.proxyPort = "7890"
        settings.rpcPort = 16899
        settings.customAria2Path = "/tmp/custom-aria2c"
        settings.appLanguage = .en

        // Values are persisted in the isolated suite...
        XCTAssertTrue(testDefaults.bool(forKey: "proxyEnabled"))
        XCTAssertEqual(testDefaults.string(forKey: "proxyHost"), "127.0.0.1")
        XCTAssertEqual(testDefaults.string(forKey: "proxyPort"), "7890")
        XCTAssertEqual(testDefaults.integer(forKey: "rpcPort"), 16899)
        XCTAssertEqual(testDefaults.string(forKey: "customAria2Path"), "/tmp/custom-aria2c")
        XCTAssertEqual(testDefaults.string(forKey: "appLanguage"), SettingsStore.AppLanguage.en.rawValue)
        XCTAssertEqual(testDefaults.stringArray(forKey: "AppleLanguages"), ["en"])

        // ...and never touch UserDefaults.standard.
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: "proxyEnabled") as? Bool,
            before["proxyEnabled"] as? Bool)
        XCTAssertEqual(
            UserDefaults.standard.string(forKey: "proxyHost"),
            before["proxyHost"] as? String)
        XCTAssertEqual(
            UserDefaults.standard.string(forKey: "proxyPort"),
            before["proxyPort"] as? String)
        XCTAssertEqual(
            UserDefaults.standard.object(forKey: "rpcPort") as? Int,
            before["rpcPort"] as? Int)
        XCTAssertEqual(
            UserDefaults.standard.string(forKey: "customAria2Path"),
            before["customAria2Path"] as? String)
        XCTAssertEqual(
            UserDefaults.standard.string(forKey: "appLanguage"),
            before["appLanguage"] as? String)
        XCTAssertEqual(
            UserDefaults.standard.stringArray(forKey: "AppleLanguages"),
            before["AppleLanguages"] as? [String])
    }

    func testAppLanguagePersistenceAndAppleLanguagesSync() {
        let settings = makeSettings()
        XCTAssertEqual(settings.appLanguage, .system)
        XCTAssertNil(testDefaults.persistentDomain(forName: suiteName)?["AppleLanguages"])

        settings.appLanguage = .en
        XCTAssertEqual(settings.appLanguage, .en)
        XCTAssertEqual(testDefaults.string(forKey: "appLanguage"), "en")
        XCTAssertEqual(
            testDefaults.persistentDomain(forName: suiteName)?["AppleLanguages"] as? [String],
            ["en"])
        XCTAssertEqual(makeSettings().appLanguage, .en)
        XCTAssertEqual(settings.appLanguage.locale.identifier, "en")

        settings.appLanguage = .zhHans
        XCTAssertEqual(settings.appLanguage, .zhHans)
        XCTAssertEqual(testDefaults.string(forKey: "appLanguage"), "zh-Hans")
        XCTAssertEqual(
            testDefaults.persistentDomain(forName: suiteName)?["AppleLanguages"] as? [String],
            ["zh-Hans"])
        XCTAssertEqual(makeSettings().appLanguage, .zhHans)
        XCTAssertEqual(settings.appLanguage.locale.identifier, "zh-Hans")

        settings.appLanguage = .system
        XCTAssertEqual(settings.appLanguage, .system)
        XCTAssertEqual(testDefaults.string(forKey: "appLanguage"), "system")
        XCTAssertNil(testDefaults.persistentDomain(forName: suiteName)?["AppleLanguages"])
        XCTAssertEqual(settings.appLanguage.locale, .autoupdatingCurrent)

        testDefaults.set("fr-FR", forKey: "appLanguage")
        XCTAssertEqual(makeSettings().appLanguage, .system)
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
        let settings = makeSettings()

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
