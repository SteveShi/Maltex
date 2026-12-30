import Foundation
import Combine
import Darwin

@MainActor
class EngineManager: ObservableObject {
    static let shared = EngineManager()

    @Published private(set) var isRunning = false
    @Published private(set) var lastMessage = ""
    @Published private(set) var activeBinaryPath = ""

    private var process: Process?

    var userDataPath: URL {
        let paths = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let appSupport = paths[0]
        return appSupport.appendingPathComponent("Maltex", isDirectory: true)
    }

    var sessionPath: URL {
        userDataPath.appendingPathComponent("download.session")
    }

    var configPath: URL {
        userDataPath.appendingPathComponent("aria2.conf")
    }

    var logPath: URL {
        userDataPath.appendingPathComponent("aria2.log")
    }

    var appLogPath: URL {
        userDataPath.appendingPathComponent("maltex.log")
    }

    var stderrPath: URL {
        userDataPath.appendingPathComponent("aria2_stderr.log")
    }

    var pidPath: URL {
        userDataPath.appendingPathComponent("aria2.pid")
    }

    func start(settings: SettingsStore = SettingsStore()) {
        guard process == nil || process?.isRunning == false else {
            print("[Engine] Already running, skip start")
            return
        }

        process = nil
        isRunning = false

        try? FileManager.default.createDirectory(
            at: userDataPath, withIntermediateDirectories: true)
        stopPreviousManagedProcessIfNeeded(settings: settings)

        guard let binURL = resolveBinaryURL(settings: settings),
              FileManager.default.fileExists(atPath: binURL.path)
        else {
            let msg = String(localized: "未找到可用的 Aria2 可执行文件")
            lastMessage = msg
            try? "[Engine] \(msg)".appendLineToURL(fileURL: appLogPath)
            return
        }

        // Verify binary before starting
        if !verifyBinary(at: binURL, expectedType: settings.aria2BinarySource) {
            let msg = "[Engine] Binary verification failed for \(binURL.path)"
            try? msg.appendLineToURL(fileURL: appLogPath)
            print(msg)

            // Auto-fallback to bundled aria2 if aria2-next fails verification
            if settings.aria2BinarySource == .bundledAria2Next {
                try? "[Engine] Attempting fallback to bundled aria2...".appendLineToURL(fileURL: appLogPath)
                let fallbackSettings = SettingsStore()
                fallbackSettings.aria2BinarySource = .bundled
                start(settings: fallbackSettings)
                return
            } else {
                lastMessage = String(localized: "Aria2 二进制文件验证失败")
                return
            }
        }

        let process = Process()
        process.executableURL = binURL
        let args = buildArguments(settings: settings)
        process.arguments = args

        if !FileManager.default.fileExists(atPath: stderrPath.path) {
            FileManager.default.createFile(atPath: stderrPath.path, contents: nil)
        }
        if let fileHandle = try? FileHandle(forWritingTo: stderrPath) {
            process.standardError = fileHandle
        }

        let fullCmd = "\(binURL.path) \(args.joined(separator: " "))"
        try? "[Engine] CMD: \(fullCmd)".appendLineToURL(fileURL: appLogPath)
        print("[Engine] Starting: \(binURL.path)")

        do {
            try process.run()
            self.process = process
            isRunning = true
            activeBinaryPath = binURL.path
            lastMessage = String(localized: "Aria2 内核已启动")
            writeManagedPID(process.processIdentifier)

            let msg = "[Engine] Process started with PID: \(process.processIdentifier)"
            try? msg.appendLineToURL(fileURL: appLogPath)
            print(msg)

            process.terminationHandler = { [weak self] terminatedProcess in
                Task { @MainActor in
                    guard let self else { return }

                    // Only update state if this is the active managed process.
                    // This prevents old processes (e.g. from a restart) from overwriting
                    // the state of a newly started process.
                    guard self.process === terminatedProcess else {
                        print("[Engine] Ignored termination of old process \(terminatedProcess.processIdentifier)")
                        return
                    }

                    self.isRunning = false
                    self.lastMessage = String(
                        format: String(localized: "Aria2 内核已停止，退出码 %d"),
                        terminatedProcess.terminationStatus
                    )
                    self.process = nil
                    self.removeManagedPID()
                }
            }

            Task {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if process.isRunning {
                    print("[Engine] Process is still running smoothly.")
                } else {
                    let exitCode = process.terminationStatus
                    let errorMsg = "[Engine] CRITICAL: Process exited immediately with code \(exitCode)"
                    try? errorMsg.appendLineToURL(fileURL: self.appLogPath)
                    print(errorMsg)

                    // Auto-fallback to bundled aria2 if aria2-next crashes immediately
                    if settings.aria2BinarySource == .bundledAria2Next {
                        try? "[Engine] aria2-next failed to start, falling back to bundled aria2...".appendLineToURL(fileURL: self.appLogPath)
                        let fallbackSettings = SettingsStore()
                        fallbackSettings.aria2BinarySource = .bundled
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        self.start(settings: fallbackSettings)
                    }
                }
            }
        } catch {
            let msg = String(
                format: String(localized: "Aria2 启动失败: %@"),
                error.localizedDescription
            )
            lastMessage = msg
            try? "[Engine] \(msg)".appendLineToURL(fileURL: appLogPath)
            print(msg)

            // Auto-fallback to bundled aria2 if aria2-next fails to launch
            if settings.aria2BinarySource == .bundledAria2Next {
                try? "[Engine] aria2-next launch failed, falling back to bundled aria2...".appendLineToURL(fileURL: appLogPath)
                let fallbackSettings = SettingsStore()
                fallbackSettings.aria2BinarySource = .bundled
                start(settings: fallbackSettings)
            }
        }
    }

    func stop(waitForExit: Bool = false) {
        if process?.isRunning == true {
            process?.terminate()
            if waitForExit {
                process?.waitUntilExit()
            }
        }
        process = nil
        isRunning = false
        lastMessage = String(localized: "Aria2 内核已停止")
        removeManagedPID()
    }

    func restart() {
        let settings = SettingsStore()
        restart(settings: settings)
    }

    func restart(settings: SettingsStore) {
        Task {
            await restartAsync(settings: settings)
        }
    }

    private func restartAsync(settings: SettingsStore) async {
        stop(waitForExit: false)
        try? await Task.sleep(nanoseconds: 500_000_000)
        start(settings: settings)
    }

    func buildArguments(settings: SettingsStore) -> [String] {
        // 双内核参数严格隔离：aria2-next v3.1.5 移除了部分标准 aria2c 选项，
        // 并新增了自有选项（--bt-encryption、--detach-share-only），不能混用。
        let isAria2Next = settings.aria2BinarySource == .bundledAria2Next
        let connectionLimit = min(max(settings.maxConnectionPerServer, 1), 128)
        var args = [
            "--enable-rpc",
            "--rpc-listen-all=\(settings.rpcListenAll ? "true" : "false")",
            "--rpc-listen-port=\(settings.rpcPort)",
            "--rpc-allow-origin-all=\(settings.rpcAllowOriginAll ? "true" : "false")",
            "--dir=\(settings.downloadPath.isEmpty ? "/tmp" : settings.downloadPath)",
            "--max-concurrent-downloads=\(settings.maxConcurrentDownloads)",
            "--max-connection-per-server=\(connectionLimit)",
            "--split=\(connectionLimit)",
            "--min-split-size=\(settings.minSplitSize)M",
            "--max-tries=\(settings.maxTries)",
            "--retry-wait=\(settings.retryWait)",
            "--timeout=\(settings.timeout)",
            "--connect-timeout=\(settings.connectTimeout)",
            "--max-download-result=\(settings.maxDownloadResult)",
            "--file-allocation=\(settings.fileAllocation)",
            "--continue=\(settings.continueDownloads ? "true" : "false")",
            "--auto-file-renaming=\(settings.autoFileRenaming ? "true" : "false")",
            "--allow-overwrite=\(settings.allowOverwrite ? "true" : "false")",
            "--check-certificate=\(settings.checkCertificate ? "true" : "false")",
            "--disable-ipv6=true",
            "--save-session-interval=\(settings.saveSessionInterval)",
            "--log=\(logPath.path)",
            "--log-level=notice",
        ]

        // 仅标准 aria2c 支持的有效参数
        if !isAria2Next {
            args.append("--disk-cache=\(settings.diskCache)M")
            args.append(
                "--content-disposition-default-utf8=\(settings.contentDispositionDefaultUTF8 ? "true" : "false")")
        }

        if !settings.userAgent.isEmpty {
            args.append("--user-agent=\(settings.userAgent)")
        }
        if !settings.referer.isEmpty {
            args.append("--referer=\(settings.referer)")
        }

        if FileManager.default.fileExists(atPath: sessionPath.path),
           let attr = try? FileManager.default.attributesOfItem(atPath: sessionPath.path),
           (attr[.size] as? UInt64 ?? 0) > 0
        {
            args.append("--input-file=\(sessionPath.path)")
        }
        args.append("--save-session=\(sessionPath.path)")

        if !settings.trackerServers.isEmpty {
            let trackers = settings.trackerServers.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: ",")
            if !trackers.isEmpty {
                args.append("--bt-tracker=\(trackers)")
            }
        }

        args.append("--listen-port=\(settings.btPort)")
        args.append("--enable-dht=true")
        args.append("--bt-enable-lpd=true")
        args.append("--enable-peer-exchange=true")
        args.append("--bt-max-peers=\(settings.btMaxPeers)")
        args.append("--seed-ratio=\(settings.seedRatio)")
        if settings.seedTime > 0 {
            args.append("--seed-time=\(settings.seedTime)")
        }

        if !isAria2Next {
            // 以下选项在 aria2-next v3.1.5 已被移除
            args.append("--dht-listen-port=\(settings.dhtPort)")
            args.append("--bt-request-peer-speed-limit=\(settings.btRequestPeerSpeedLimit)K")
            if settings.btSaveMetadata {
                args.append("--bt-save-metadata=true")
            }
            if settings.btForceEncryption {
                args.append("--bt-require-crypto=true")
                args.append("--bt-min-crypto-level=arc4")
            }
        }

        if isAria2Next {
            // aria2-next 独有参数
            if settings.btForceEncryption {
                args.append("--bt-encryption=required")
            }
            // aria2-next 2.4.2+ 独有：统计并发时排除仅做种任务
            if settings.detachShareOnly {
                args.append("--detach-share-only=true")
            }
        }
        if !settings.rpcSecret.isEmpty {
            args.append("--rpc-secret=\(settings.rpcSecret)")
        }
        if let downloadLimit = normalizedSpeedLimit(
            settings.maxOverallDownloadLimit, allowDecimal: isAria2Next)
        {
            args.append("--max-overall-download-limit=\(downloadLimit)")
        }
        if let uploadLimit = normalizedSpeedLimit(
            settings.maxOverallUploadLimit, allowDecimal: isAria2Next)
        {
            args.append("--max-overall-upload-limit=\(uploadLimit)")
        }
        if settings.proxyEnabled && !settings.proxyHost.isEmpty {
            let proxyURL = "\(settings.proxyHost):\(settings.proxyPort)"
            args.append("--all-proxy=\(proxyURL)")
            if !settings.proxyUser.isEmpty {
                args.append("--all-proxy-user=\(settings.proxyUser)")
                args.append("--all-proxy-passwd=\(settings.proxyPass)")
            }
        }

        let extraArguments = settings.extraAria2Arguments
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        args.append(contentsOf: extraArguments)
        return args
    }

    /// 归一化限速输入：空或 "0" 视为不限（返回 nil）。
    /// 纯数字按 KB/s 处理（追加 K）；带单位或小数（如 1.5M）在 `allowDecimal == true`（aria2-next）时原样传递。
    /// 当 `allowDecimal == false`（标准 aria2c）时，小数限速会被换算为整数单位，
    /// 避免切回标准内核时因 "1.5M" 这类非法值启动崩溃。
    func normalizedSpeedLimit(_ raw: String, allowDecimal: Bool = true) -> String? {
        let value = raw.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty, value != "0" else { return nil }
        if value.range(of: "^[0-9]+$", options: .regularExpression) != nil {
            return "\(value)K"
        }
        if allowDecimal {
            return value
        }
        return normalizedIntegerSpeedLimit(from: value)
    }

    /// 将带单位（可含小数）的限速换算为标准 aria2c 可接受的整数单位写法。
    ///
    /// 例：`1.5M` → `1536K`，`0.5G` → `512M`，`1.5K` → `1536`；无法识别或数值 <= 0 时返回 nil。
    private func normalizedIntegerSpeedLimit(from value: String) -> String? {
        guard let unitCharacter = value.last,
              let unit = SpeedLimitUnit(character: unitCharacter),
              let amount = Double(value.dropLast()),
              amount > 0
        else { return nil }

        let totalBytes = (amount * Double(unit.bytesPerUnit)).rounded()
        guard totalBytes > 0 else { return nil }
        let scaled = Int64(totalBytes)

        // 取仍能整除的最大单位，保证输出结果为纯整数（不带小数点）。
        for candidate in SpeedLimitUnit.allCases where scaled % candidate.bytesPerUnit == 0 {
            return "\(scaled / candidate.bytesPerUnit)\(candidate.suffix)"
        }
        // 非整 KB 的极小数值：标准 aria2c 最小粒度即为字节，直接输出整数。
        return "\(scaled)"
    }

    func resolveBinaryURL(settings: SettingsStore) -> URL? {
        switch settings.aria2BinarySource {
        case .bundled:
            return bundledBinaryURL()
        case .bundledAria2Next:
            return bundledAria2NextBinaryURL()
        case .commandLine:
            return commandLineBinaryURL()
        case .custom:
            guard !settings.customAria2Path.isEmpty else { return nil }
            return URL(fileURLWithPath: settings.customAria2Path)
        }
    }

    private func bundledBinaryURL() -> URL? {
        if let bundleBin = Bundle.main.url(forResource: "aria2c", withExtension: nil) {
            return bundleBin
        }
        let currentDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        return currentDir.appendingPathComponent("extra/darwin/arm64/engine/aria2c")
    }

    private func bundledAria2NextBinaryURL() -> URL? {
        if let bundleBin = Bundle.main.url(forResource: "aria2-next", withExtension: nil) {
            return bundleBin
        }
        let currentDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        return currentDir.appendingPathComponent("extra/darwin/arm64/engine/aria2-next")
    }

    private func commandLineBinaryURL() -> URL? {
        let candidates = [
            "/opt/homebrew/bin/aria2c",
            "/usr/local/bin/aria2c",
            "/usr/bin/aria2c",
        ]

        for candidate in candidates where FileManager.default.isExecutableFile(atPath: candidate) {
            return URL(fileURLWithPath: candidate)
        }

        return nil
    }

    private func writeManagedPID(_ pid: Int32) {
        try? "\(pid)".write(to: pidPath, atomically: true, encoding: .utf8)
    }

    private func removeManagedPID() {
        try? FileManager.default.removeItem(at: pidPath)
    }

    func verifyBinary(at url: URL, expectedType: SettingsStore.Aria2BinarySource) -> Bool {
        // Check if file is executable
        guard FileManager.default.isExecutableFile(atPath: url.path) else {
            print("[Engine] Binary is not executable: \(url.path)")
            return false
        }

        // For aria2-next, verify it's actually aria2-next by checking version output
        if expectedType == .bundledAria2Next {
            let process = Process()
            process.executableURL = url
            process.arguments = ["--version"]

            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe

            do {
                try process.run()
                process.waitUntilExit()

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8) {
                    // 兼容 v3.1.5 的 "aria2-next version 3.1.5" 与 v2.x 的 "Aria2 Next 2.6.4"
                    let isAria2Next = output.localizedCaseInsensitiveContains("aria2-next")
                        || output.localizedCaseInsensitiveContains("aria2 next")
                    if !isAria2Next {
                        print("[Engine] Binary verification failed: expected Aria2 Next but got different version")
                        print("[Engine] Version output: \(output.prefix(200))")
                    }
                    return isAria2Next
                }
            } catch {
                print("[Engine] Failed to verify binary: \(error)")
                return false
            }
        }

        // For other types, basic executable check is sufficient
        return true
    }

    private func stopPreviousManagedProcessIfNeeded(settings: SettingsStore? = nil) {
        if let pidString = try? String(contentsOf: pidPath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let pid = Int32(pidString),
              pid > 0
        {
            if kill(pid, 0) == 0 {
                kill(pid, SIGTERM)
                usleep(300_000)

                if kill(pid, 0) == 0 {
                    kill(pid, SIGKILL)
                }
            }
            removeManagedPID()
        }

        // 清理可能残留的孤儿 aria2 进程（例如来自单元测试或异常崩溃，避免端口被占用导致启动失败）
        let port = settings?.rpcPort ?? 16800
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-f", "aria2.*--rpc-listen-port=\(port)"]
        try? pkill.run()
        pkill.waitUntilExit()
        usleep(200_000)
    }
}

/// aria2 限速单位，用于在标准内核下把带小数的限速换算为整数单位。
/// `allCases` 顺序为从大到小，便于优先选取最大可整除单位。
enum SpeedLimitUnit: CaseIterable {
    case gigabyte
    case megabyte
    case kilobyte

    init?(character: Character) {
        switch character {
        case "g", "G":
            self = .gigabyte
        case "m", "M":
            self = .megabyte
        case "k", "K":
            self = .kilobyte
        default:
            return nil
        }
    }

    var suffix: String {
        switch self {
        case .gigabyte: "G"
        case .megabyte: "M"
        case .kilobyte: "K"
        }
    }

    var bytesPerUnit: Int64 {
        switch self {
        case .gigabyte: 1024 * 1024 * 1024
        case .megabyte: 1024 * 1024
        case .kilobyte: 1024
        }
    }
}

extension String {
    func appendLineToURL(fileURL: URL) throws {
        let line = self + "\n"
        guard let data = line.data(using: .utf8) else { return }

        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: fileURL, options: .atomic)
        }
    }
}
