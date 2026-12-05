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
        XCTAssertTrue(args.contains("--max-overall-upload-limit=1.5M"))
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

        let validNext = tempDir.appendingPathComponent("aria2-next")
        try "#!/bin/sh\necho 'Aria2 Next 2.6.4'\n".write(to: validNext, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: validNext.path)
        XCTAssertTrue(engine.verifyBinary(at: validNext, expectedType: .bundledAria2Next))

        let wrongVersion = tempDir.appendingPathComponent("aria2-standard")
        try "#!/bin/sh\necho 'aria2 version 1.37.0'\n".write(to: wrongVersion, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrongVersion.path)
        XCTAssertFalse(engine.verifyBinary(at: wrongVersion, expectedType: .bundledAria2Next))
        XCTAssertTrue(engine.verifyBinary(at: wrongVersion, expectedType: .bundled))
    }
}
