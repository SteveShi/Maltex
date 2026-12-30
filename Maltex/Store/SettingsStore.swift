import AppKit
import Foundation
import SwiftUI

class SettingsStore: ObservableObject {
    enum Aria2BinarySource: String, CaseIterable, Identifiable {
        case bundled
        case bundledAria2Next
        case commandLine
        case custom

        var id: String { rawValue }

        var localizedName: LocalizedStringKey {
            switch self {
            case .bundled: "内置 Aria2"
            case .bundledAria2Next: "内置 Aria2 Next（实验）"
            case .commandLine: "命令行 Aria2"
            case .custom: "自定义 Aria2"
            }
        }
    }

    enum SpeedDisplayMode: String, CaseIterable, Identifiable, Codable {
        case both
        case menuBarOnly
        case dockOnly

        var id: String { rawValue }

        var localizedName: LocalizedStringKey {
            switch self {
            case .both: "同时显示"
            case .menuBarOnly: "只显示菜单栏图标"
            case .dockOnly: "只显示 Dock 图标"
            }
        }
    }

    enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
        case system
        case light
        case dark

        var id: String { rawValue }

        var localizedName: LocalizedStringKey {
            switch self {
            case .system: "跟随系统"
            case .light: "浅色"
            case .dark: "深色"
            }
        }

        var preferredColorScheme: ColorScheme? {
            switch self {
            case .system: nil
            case .light: .light
            case .dark: .dark
            }
        }

        var nsAppearance: NSAppearance? {
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
        case system
        case zhHans = "zh-Hans"
        case en

        var id: String { rawValue }

        var localizedName: LocalizedStringKey {
            switch self {
            case .system: "跟随系统"
            case .zhHans: "简体中文"
            case .en: "English"
            }
        }

        var locale: Locale {
            switch self {
            case .system: .autoupdatingCurrent
            case .zhHans: Locale(identifier: "zh-Hans")
            case .en: Locale(identifier: "en")
            }
        }

        var appleLanguagesValue: [String]? {
            switch self {
            case .system: nil
            case .zhHans: ["zh-Hans"]
            case .en: ["en"]
            }
        }
    }

    private let defaults: UserDefaults

    // General
    @AppStorage var maxConcurrentDownloads: Int
    @AppStorage var maxConnectionPerServer: Int
    @AppStorage var downloadPath: String

    @AppStorage var launchAtLogin: Bool
    @AppStorage var autoResumeTasks: Bool
    @AppStorage var notificationEnabled: Bool
    @AppStorage var showSpeedInDock: Bool
    @AppStorage private var speedDisplayModeRaw: String
    @AppStorage private var appearanceModeRaw: String
    @AppStorage private var appLanguageRaw: String

    var appearanceMode: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceModeRaw) ?? .system }
        set { appearanceModeRaw = newValue.rawValue }
    }

    var appLanguage: AppLanguage {
        get { AppLanguage(rawValue: appLanguageRaw) ?? .system }
        set {
            appLanguageRaw = newValue.rawValue
            if let languages = newValue.appleLanguagesValue {
                defaults.set(languages, forKey: "AppleLanguages")
            } else {
                defaults.removeObject(forKey: "AppleLanguages")
            }
        }
    }

    var speedDisplayMode: SpeedDisplayMode {
        get { SpeedDisplayMode(rawValue: speedDisplayModeRaw) ?? .both }
        set {
            speedDisplayModeRaw = newValue.rawValue
            let showInDock = (newValue == .both || newValue == .dockOnly)
            if showSpeedInDock != showInDock {
                showSpeedInDock = showInDock
            }
        }
    }

    // RPC
    @AppStorage var rpcHost: String
    @AppStorage var rpcPort: Int
    @AppStorage var rpcSecret: String
    @AppStorage var rpcSSL: Bool
    @AppStorage var rpcListenAll: Bool
    @AppStorage var rpcAllowOriginAll: Bool

    // Engine / Advanced
    @AppStorage private var aria2BinarySourceRaw: String
    @AppStorage var aria2StartOnLaunch: Bool
    @AppStorage var customAria2Path: String
    // 限速：空或 "0" 表示不限；支持 K/M 单位，小数（如 1.5M）需 aria2-next
    @AppStorage var maxOverallDownloadLimit: String
    @AppStorage var maxOverallUploadLimit: String
    @AppStorage var minSplitSize: Int
    @AppStorage var maxTries: Int
    @AppStorage var retryWait: Int
    @AppStorage var timeout: Int
    @AppStorage var connectTimeout: Int
    @AppStorage var diskCache: Int
    @AppStorage var saveSessionInterval: Int
    @AppStorage var maxDownloadResult: Int
    @AppStorage var fileAllocation: String
    @AppStorage var continueDownloads: Bool
    @AppStorage var autoFileRenaming: Bool
    @AppStorage var allowOverwrite: Bool
    @AppStorage var checkCertificate: Bool
    @AppStorage var contentDispositionDefaultUTF8: Bool
    @AppStorage var userAgent: String
    @AppStorage var referer: String
    @AppStorage var extraAria2Arguments: String

    // Proxy
    @AppStorage var proxyEnabled: Bool
    @AppStorage var proxyHost: String
    @AppStorage var proxyPort: String
    @AppStorage var proxyUser: String
    @AppStorage var proxyPass: String

    // BT Settings
    @AppStorage var trackerServers: String
    @AppStorage var btPort: Int
    @AppStorage var dhtPort: Int
    @AppStorage var btSaveMetadata: Bool
    @AppStorage var detachShareOnly: Bool
    @AppStorage var btAutoStart: Bool
    @AppStorage var btForceEncryption: Bool
    @AppStorage var btMaxPeers: Int
    @AppStorage var btRequestPeerSpeedLimit: Int
    @AppStorage var seedRatio: Double
    @AppStorage var seedTime: Int

    var aria2BinarySource: Aria2BinarySource {
        get { Aria2BinarySource(rawValue: aria2BinarySourceRaw) ?? .bundled }
        set { aria2BinarySourceRaw = newValue.rawValue }
    }

    // Tracker Source Management
    @AppStorage private var selectedTrackerSourceURLsJSON: String
    @AppStorage private var customTrackerSourceURLsJSON: String
    @AppStorage var autoSyncTracker: Bool
    @AppStorage var lastTrackerSyncTime: Double

    /// Creates a settings store backed by an isolated `UserDefaults` suite when provided.
    ///
    /// - Parameter defaults: The backing defaults store. Defaults to `.standard` for the app,
    ///   while unit tests inject a fresh per-test suite so they never pollute the shared plist.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        _maxConcurrentDownloads = AppStorage(wrappedValue: 5, "maxConcurrentDownloads", store: defaults)
        _maxConnectionPerServer = AppStorage(wrappedValue: 16, "maxConnectionPerServer", store: defaults)
        _downloadPath = AppStorage(
            wrappedValue: SettingsStore.defaultDownloadPath, "downloadPath", store: defaults)

        _launchAtLogin = AppStorage(wrappedValue: false, "launchAtLogin", store: defaults)
        _autoResumeTasks = AppStorage(wrappedValue: true, "autoResumeTasks", store: defaults)
        _notificationEnabled = AppStorage(wrappedValue: true, "notificationEnabled", store: defaults)
        _showSpeedInDock = AppStorage(wrappedValue: true, "showSpeedInDock", store: defaults)
        _speedDisplayModeRaw = AppStorage(
            wrappedValue: SpeedDisplayMode.both.rawValue, "speedDisplayMode", store: defaults)
        _appearanceModeRaw = AppStorage(
            wrappedValue: AppearanceMode.system.rawValue, "appearanceMode", store: defaults)
        _appLanguageRaw = AppStorage(
            wrappedValue: AppLanguage.system.rawValue, "appLanguage", store: defaults)

        _rpcHost = AppStorage(wrappedValue: "127.0.0.1", "rpcHost", store: defaults)
        _rpcPort = AppStorage(wrappedValue: 16800, "rpcPort", store: defaults)
        _rpcSecret = AppStorage(wrappedValue: "", "rpcSecret", store: defaults)
        _rpcSSL = AppStorage(wrappedValue: false, "rpcSSL", store: defaults)
        _rpcListenAll = AppStorage(wrappedValue: false, "rpcListenAll", store: defaults)
        _rpcAllowOriginAll = AppStorage(wrappedValue: true, "rpcAllowOriginAll", store: defaults)

        _aria2BinarySourceRaw = AppStorage(
            wrappedValue: Aria2BinarySource.bundled.rawValue, "aria2BinarySource", store: defaults)
        _aria2StartOnLaunch = AppStorage(wrappedValue: true, "aria2StartOnLaunch", store: defaults)
        _customAria2Path = AppStorage(wrappedValue: "", "customAria2Path", store: defaults)
        _maxOverallDownloadLimit = AppStorage(
            wrappedValue: "0", "maxOverallDownloadLimit", store: defaults)
        _maxOverallUploadLimit = AppStorage(wrappedValue: "0", "maxOverallUploadLimit", store: defaults)
        _minSplitSize = AppStorage(wrappedValue: 20, "minSplitSize", store: defaults)
        _maxTries = AppStorage(wrappedValue: 5, "maxTries", store: defaults)
        _retryWait = AppStorage(wrappedValue: 5, "retryWait", store: defaults)
        _timeout = AppStorage(wrappedValue: 60, "timeout", store: defaults)
        _connectTimeout = AppStorage(wrappedValue: 30, "connectTimeout", store: defaults)
        _diskCache = AppStorage(wrappedValue: 16, "diskCache", store: defaults)
        _saveSessionInterval = AppStorage(wrappedValue: 60, "saveSessionInterval", store: defaults)
        _maxDownloadResult = AppStorage(wrappedValue: 1000, "maxDownloadResult", store: defaults)
        _fileAllocation = AppStorage(wrappedValue: "prealloc", "fileAllocation", store: defaults)
        _continueDownloads = AppStorage(wrappedValue: true, "continueDownloads", store: defaults)
        _autoFileRenaming = AppStorage(wrappedValue: true, "autoFileRenaming", store: defaults)
        _allowOverwrite = AppStorage(wrappedValue: false, "allowOverwrite", store: defaults)
        _checkCertificate = AppStorage(wrappedValue: true, "checkCertificate", store: defaults)
        _contentDispositionDefaultUTF8 = AppStorage(
            wrappedValue: true, "contentDispositionDefaultUTF8", store: defaults)
        _userAgent = AppStorage(wrappedValue: "", "userAgent", store: defaults)
        _referer = AppStorage(wrappedValue: "", "referer", store: defaults)
        _extraAria2Arguments = AppStorage(wrappedValue: "", "extraAria2Arguments", store: defaults)

        _proxyEnabled = AppStorage(wrappedValue: false, "proxyEnabled", store: defaults)
        _proxyHost = AppStorage(wrappedValue: "", "proxyHost", store: defaults)
        _proxyPort = AppStorage(wrappedValue: "", "proxyPort", store: defaults)
        _proxyUser = AppStorage(wrappedValue: "", "proxyUser", store: defaults)
        _proxyPass = AppStorage(wrappedValue: "", "proxyPass", store: defaults)

        _trackerServers = AppStorage(
            wrappedValue: SettingsStore.defaultTrackers, "trackerServers", store: defaults)
        _btPort = AppStorage(wrappedValue: 6881, "btPort", store: defaults)
        _dhtPort = AppStorage(wrappedValue: 6882, "dhtPort", store: defaults)
        _btSaveMetadata = AppStorage(wrappedValue: false, "btSaveMetadata", store: defaults)
        _detachShareOnly = AppStorage(wrappedValue: false, "detachShareOnly", store: defaults)
        _btAutoStart = AppStorage(wrappedValue: true, "btAutoStart", store: defaults)
        _btForceEncryption = AppStorage(wrappedValue: false, "btForceEncryption", store: defaults)
        _btMaxPeers = AppStorage(wrappedValue: 55, "btMaxPeers", store: defaults)
        _btRequestPeerSpeedLimit = AppStorage(
            wrappedValue: 50, "btRequestPeerSpeedLimit", store: defaults)
        _seedRatio = AppStorage(wrappedValue: 1.0, "seedRatio", store: defaults)
        _seedTime = AppStorage(wrappedValue: 0, "seedTime", store: defaults)

        _selectedTrackerSourceURLsJSON = AppStorage(
            wrappedValue: "[]", "selectedTrackerSourceURLs", store: defaults)
        _customTrackerSourceURLsJSON = AppStorage(
            wrappedValue: "[]", "customTrackerSourceURLs", store: defaults)
        _autoSyncTracker = AppStorage(wrappedValue: true, "autoSyncTracker", store: defaults)
        _lastTrackerSyncTime = AppStorage(wrappedValue: 0, "lastTrackerSyncTime", store: defaults)
    }

    var selectedTrackerSourceURLs: [String] {
        get {
            let decoded = (try? JSONDecoder().decode([String].self, from: Data(selectedTrackerSourceURLsJSON.utf8))) ?? []
            return decoded.isEmpty ? TrackerPresets.defaultSelectedURLs : decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let json = String(data: data, encoding: .utf8) {
                selectedTrackerSourceURLsJSON = json
            }
        }
    }

    var customTrackerSourceURLs: [String] {
        get { (try? JSONDecoder().decode([String].self, from: Data(customTrackerSourceURLsJSON.utf8))) ?? [] }
        set {
            if let data = try? JSONEncoder().encode(newValue), let json = String(data: data, encoding: .utf8) {
                customTrackerSourceURLsJSON = json
            }
        }
    }

    var lastTrackerSyncDate: Date? {
        lastTrackerSyncTime > 0 ? Date(timeIntervalSince1970: lastTrackerSyncTime) : nil
    }

    private static var defaultDownloadPath: String {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? ""
    }

    static let defaultTrackers = """
        http://tracker.files.fm:6969/announce
        http://tracker.gbitt.info:80/announce
        http://tracker.noobsubs.net:80/announce
        https://tracker.nanoha.org:443/announce
        http://tracker.bt4g.com:2095/announce
        udp://tracker.opentrackr.org:1337/announce
        udp://tracker.openbittorrent.com:6969/announce
        udp://exodus.desync.com:6969/announce
        udp://www.torrent.eu.org:451/announce
        udp://tracker.torrent.eu.org:451/announce
        udp://retracker.lanta-net.ru:2710/announce
        udp://open.stealth.si:80/announce
        udp://ipv4.tracker.harry.lu:80/announce
        udp://explodie.org:6969/announce
        """
}
