import XCTest
@testable import Maltex

@MainActor
final class EngineManagerTests: XCTestCase {
    private let defaultsKeys = [
        "aria2BinarySource",
        "customAria2Path",
        "detachShareOnly",
        "maxOverallDownloadLimit",
        "maxOverallUploadLimit",
        "proxyEnabled",
        "proxyHost",
        "proxyPort",
        "proxyUser",
        "proxyPass",
        "rpcPort",
        "rpcSecret",
        "extraAria2Arguments",
        "btSaveMetadata",
        "btForceEncryption",
        "maxConnectionPerServer",
    ]
    private var savedDefaults: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        savedDefaults = defaultsKeys.reduce(into: [:]) { result, key in
            result[key] = UserDefaults.standard.object(forKey: key)
        }
        for key in defaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    override func tearDown() {
        for key in defaultsKeys {
            UserDefaults.standard.removeObject(forKey: key)
        }
        for (key, value) in savedDefaults {
            UserDefaults.standard.set(value, forKey: key)
        }
        savedDefaults = [:]
        super.tearDown()
    }

    func testNormalizedSpeedLimitHandlesZeroEmptyPlainNumbersAndUnits() {
        let engine = EngineManager()
        XCTAssertNil(engine.normalizedSpeedLimit(""))
        XCTAssertNil(engine.normalizedSpeedLimit("   "))
        XCTAssertNil(engine.normalizedSpeedLimit("0"))
        XCTAssertEqual(engine.normalizedSpeedLimit("512"), "512K")
        XCTAssertEqual(engine.normalizedSpeedLimit(" 1024 "), "1024K")
        XCTAssertEqual(engine.normalizedSpeedLimit("1.5M"), "1.5M")
        XCTAssertEqual(engine.normalizedSpeedLimit("2M"), "2M")
    }

    func testNormalizedSpeedLimitConvertsDecimalsForStandardAria2() {
        let engine = EngineManager()
        XCTAssertEqual(engine.normalizedSpeedLimit("1.5M", allowDecimal: false), "1536K")
        XCTAssertEqual(engine.normalizedSpeedLimit("0.5G", allowDecimal: false), "512M")
        XCTAssertEqual(engine.normalizedSpeedLimit("1.5K", allowDecimal: false), "1536")
        XCTAssertEqual(engine.normalizedSpeedLimit("2M", allowDecimal: false), "2M")
        XCTAssertNil(engine.normalizedSpeedLimit("0M", allowDecimal: false))
    }

    func testDualEngineCLIArgumentIsolation() {
        let engine = EngineManager()
        let settings = SettingsStore()
        settings.btSaveMetadata = true
        settings.btForceEncryption = true
        settings.detachShareOnly = true
        settings.maxOverallUploadLimit = "1.5M"

        settings.aria2BinarySource = .bundled
        let standardArgs = engine.buildArguments(settings: settings)
        XCTAssertTrue(standardArgs.contains("--disk-cache=16M"))
        XCTAssertTrue(standardArgs.contains("--content-disposition-default-utf8=true"))
        XCTAssertTrue(standardArgs.contains("--dht-listen-port=6882"))
        XCTAssertTrue(standardArgs.contains("--bt-request-peer-speed-limit=50K"))
        XCTAssertTrue(standardArgs.contains("--bt-save-metadata=true"))
        XCTAssertTrue(standardArgs.contains("--bt-require-crypto=true"))
        XCTAssertTrue(standardArgs.contains("--bt-min-crypto-level=arc4"))
        XCTAssertTrue(standardArgs.contains("--max-overall-upload-limit=1536K"))
        XCTAssertFalse(standardArgs.contains("--bt-encryption=required"))
        XCTAssertFalse(standardArgs.contains("--detach-share-only=true"))

        settings.aria2BinarySource = .bundledAria2Next
        let nextArgs = engine.buildArguments(settings: settings)
        XCTAssertTrue(nextArgs.contains("--bt-encryption=required"))
        XCTAssertTrue(nextArgs.contains("--detach-share-only=true"))
        XCTAssertTrue(nextArgs.contains("--max-overall-upload-limit=1.5M"))
        XCTAssertFalse(nextArgs.contains(where: { $0.hasPrefix("--disk-cache=") }))
        XCTAssertFalse(nextArgs.contains(where: { $0.hasPrefix("--content-disposition-default-utf8=") }))
        XCTAssertFalse(nextArgs.contains(where: { $0.hasPrefix("--dht-listen-port=") }))
        XCTAssertFalse(nextArgs.contains(where: { $0.hasPrefix("--bt-request-peer-speed-limit=") }))
        XCTAssertFalse(nextArgs.contains("--bt-save-metadata=true"))
        XCTAssertFalse(nextArgs.contains("--bt-require-crypto=true"))
        XCTAssertFalse(nextArgs.contains("--bt-min-crypto-level=arc4"))
    }

    func testDetachShareOnlyIsEmittedOnlyForAria2Next() {
        let engine = EngineManager()
        let settings = SettingsStore()
        settings.detachShareOnly = true

        settings.aria2BinarySource = .bundled
        let standardArgs = engine.buildArguments(settings: settings)
        XCTAssertFalse(standardArgs.contains("--detach-share-only=true"))

        settings.aria2BinarySource = .bundledAria2Next
        let nextArgs = engine.buildArguments(settings: settings)
        XCTAssertTrue(nextArgs.contains("--detach-share-only=true"))
    }

    func testBuildArgumentsIncludesRPCSecretProxyAndSpeedLimits() {
        let engine = EngineManager()
        let settings = SettingsStore()
        settings.rpcPort = 16899
        settings.rpcSecret = "topsecret"
        settings.maxOverallDownloadLimit = "500"
        settings.maxOverallUploadLimit = "1.5M"
        settings.proxyEnabled = true
        settings.proxyHost = "127.0.0.1"
        settings.proxyPort = "7890"
        settings.extraAria2Arguments = "--split=8\n--max-tries=3"

        let args = engine.buildArguments(settings: settings)

        XCTAssertTrue(args.contains("--rpc-listen-port=16899"))
        XCTAssertTrue(args.contains("--rpc-secret=topsecret"))
        XCTAssertTrue(args.contains("--max-overall-download-limit=500K"))
        XCTAssertTrue(args.contains("--max-overall-upload-limit=1536K"))
        XCTAssertTrue(args.contains("--all-proxy=127.0.0.1:7890"))
        XCTAssertTrue(args.contains("--split=8"))
        XCTAssertTrue(args.contains("--max-tries=3"))
    }

    func testResolveBinaryURLForCustomSource() {
        let engine = EngineManager()
        let settings = SettingsStore()
        settings.aria2BinarySource = .custom

        settings.customAria2Path = ""
        XCTAssertNil(engine.resolveBinaryURL(settings: settings))

        settings.customAria2Path = "/tmp/custom-aria2c"
        XCTAssertEqual(engine.resolveBinaryURL(settings: settings)?.path, "/tmp/custom-aria2c")
    }

    func testVerifyBinaryChecksAria2NextVersionSignatureAndExecutability() throws {
        let engine = EngineManager()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maltex-verify-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let nonExec = tempDir.appendingPathComponent("nonexec")
        try "#!/bin/sh\necho 'Aria2 Next 2.6.4'\n".write(to: nonExec, atomically: true, encoding: .utf8)
        XCTAssertFalse(engine.verifyBinary(at: nonExec, expectedType: .bundled))

        let validNextV2 = tempDir.appendingPathComponent("aria2-next-v2")
        try "#!/bin/sh\necho 'Aria2 Next 2.6.4'\n".write(to: validNextV2, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: validNextV2.path)
        XCTAssertTrue(engine.verifyBinary(at: validNextV2, expectedType: .bundledAria2Next))

        let validNextV3 = tempDir.appendingPathComponent("aria2-next-v3")
        try "#!/bin/sh\necho 'aria2-next version 3.1.5'\n".write(to: validNextV3, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: validNextV3.path)
        XCTAssertTrue(engine.verifyBinary(at: validNextV3, expectedType: .bundledAria2Next))

        let wrongVersion = tempDir.appendingPathComponent("aria2-standard")
        try "#!/bin/sh\necho 'aria2 version 1.37.0'\n".write(to: wrongVersion, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrongVersion.path)
        XCTAssertFalse(engine.verifyBinary(at: wrongVersion, expectedType: .bundledAria2Next))
        XCTAssertTrue(engine.verifyBinary(at: wrongVersion, expectedType: .bundled))
    }

    func testEngineCapabilitiesDetectionAndIsolation() throws {
        let standardJSON = """
        {
            "version": "1.37.0",
            "enabledFeatures": ["Async DNS", "BitTorrent", "GZip", "HTTPS", "Message Digest", "Metalink", "XML-RPC", "SFTP"]
        }
        """.data(using: .utf8)!
        let standardCaps = EngineCapabilities(
            from: try JSONDecoder().decode(EngineVersionResponse.self, from: standardJSON)
        )
        XCTAssertTrue(standardCaps.isVerified)
        XCTAssertFalse(standardCaps.isAria2Next)
        XCTAssertFalse(standardCaps.isAria2NextV3)
        XCTAssertFalse(standardCaps.supportsExperimentalLinks)
        XCTAssertFalse(standardCaps.supportsMoveDownload)
        XCTAssertFalse(standardCaps.supportsBtExtendedActions)
        XCTAssertFalse(standardCaps.supportsSingleGIDMagnetSelection)
        XCTAssertFalse(standardCaps.supportsMediaDownloads)
        XCTAssertEqual(standardCaps.displayName, "aria2 1.37.0")

        let nextV3JSON = """
        {
            "version": "3.1.5",
            "product": "aria2-next",
            "rpcVersion": "1",
            "enabledFeatures": ["BitTorrent", "ED2K", "GZip", "HTTPS", "HLS/DASH", "Message Digest", "Metalink", "SFTP"],
            "mediaFeatures": ["request-contexts", "stable-track-ids", "structured-errors", "captured-inputs"],
            "downloadFeatures": ["filename-hints", "filename-resolution"]
        }
        """.data(using: .utf8)!
        let nextV3Caps = EngineCapabilities(
            from: try JSONDecoder().decode(EngineVersionResponse.self, from: nextV3JSON)
        )
        XCTAssertTrue(nextV3Caps.isVerified)
        XCTAssertTrue(nextV3Caps.isAria2Next)
        XCTAssertTrue(nextV3Caps.isAria2NextV3)
        XCTAssertTrue(nextV3Caps.supportsExperimentalLinks)
        XCTAssertTrue(nextV3Caps.supportsMoveDownload)
        XCTAssertTrue(nextV3Caps.supportsBtExtendedActions)
        XCTAssertTrue(nextV3Caps.supportsSingleGIDMagnetSelection)
        XCTAssertTrue(nextV3Caps.supportsMediaDownloads)
        XCTAssertEqual(nextV3Caps.displayName, "aria2-next 3.1.5")

        let legacyNextJSON = """
        {
            "version": "2.6.4",
            "enabledFeatures": ["BitTorrent", "ED2K", "HTTPS"]
        }
        """.data(using: .utf8)!
        let legacyNextCaps = EngineCapabilities(
            from: try JSONDecoder().decode(EngineVersionResponse.self, from: legacyNextJSON)
        )
        XCTAssertTrue(legacyNextCaps.isAria2Next)
        XCTAssertFalse(legacyNextCaps.isAria2NextV3)
        XCTAssertFalse(legacyNextCaps.supportsMoveDownload)
        XCTAssertFalse(legacyNextCaps.supportsBtExtendedActions)
        XCTAssertFalse(legacyNextCaps.supportsSingleGIDMagnetSelection)
    }

    func testMaxConnectionPerServerSupportsUpTo128AndClampsBounds() {
        let engine = EngineManager()
        let settings = SettingsStore()

        settings.maxConnectionPerServer = 128
        let args128 = engine.buildArguments(settings: settings)
        XCTAssertTrue(args128.contains("--max-connection-per-server=128"))
        XCTAssertTrue(args128.contains("--split=128"))

        settings.maxConnectionPerServer = 256
        let argsClampedHigh = engine.buildArguments(settings: settings)
        XCTAssertTrue(argsClampedHigh.contains("--max-connection-per-server=128"))
        XCTAssertTrue(argsClampedHigh.contains("--split=128"))

        settings.maxConnectionPerServer = 0
        let argsClampedLow = engine.buildArguments(settings: settings)
        XCTAssertTrue(argsClampedLow.contains("--max-connection-per-server=1"))
        XCTAssertTrue(argsClampedLow.contains("--split=1"))
    }
}
