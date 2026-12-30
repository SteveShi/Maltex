import Foundation
import Network

// MARK: - TrackerService

/// Service for fetching BT tracker lists from remote sources and merging them.
/// Inspired by motrix-next's `tracker.ts` and `tracker.rs` approach.
@MainActor
@Observable
final class TrackerService {
    private(set) var isSyncing = false
    private(set) var isProbing = false

    /// Generation counter to discard results from cancelled probes.
    private var probeGeneration = 0

    /// Maximum number of probes kept in flight at the same time.
    private nonisolated static let maxConcurrentProbes = 8

    /// Timeout applied to each individual HTTP/HTTPS or UDP probe.
    private nonisolated static let probeTimeoutSeconds: TimeInterval = 5

    /// BEP-15 protocol magic constant (`0x41727101980`) sent as the connect request ID.
    private nonisolated static let udpProtocolMagic: UInt64 = 0x0000_0417_2710_1980

    /// Fetches tracker lists from the given source URLs concurrently,
    /// merges and deduplicates them.
    ///
    /// - Parameters:
    ///   - sourceURLs: URLs pointing to plain-text tracker list files
    ///   - proxyHost: Optional HTTP proxy host
    ///   - proxyPort: Optional HTTP proxy port
    /// - Returns: A structured result with merged trackers and per-URL failures
    func fetchTrackers(
        from sourceURLs: [String],
        proxyHost: String? = nil,
        proxyPort: String? = nil
    ) async -> TrackerFetchResult {
        guard !sourceURLs.isEmpty else {
            return TrackerFetchResult(trackers: [], failures: [])
        }

        isSyncing = true
        defer { isSyncing = false }

        let session = buildSession(proxyHost: proxyHost, proxyPort: proxyPort)
        defer { session.finishTasksAndInvalidate() }

        var allBodies: [String] = []
        var failures: [TrackerFetchResult.Failure] = []

        // Fetch sources concurrently using TaskGroup
        let results = await withTaskGroup(
            of: (String, Result<String, Error>).self,
            returning: [(String, Result<String, Error>)].self
        ) { group in
            for urlString in sourceURLs {
                group.addTask { [session] in
                    do {
                        let body = try await self.fetchSingle(
                            urlString: urlString, session: session)
                        return (urlString, .success(body))
                    } catch {
                        return (urlString, .failure(error))
                    }
                }
            }

            var collected: [(String, Result<String, Error>)] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }

        for (url, result) in results {
            switch result {
            case .success(let body):
                allBodies.append(body)
            case .failure(let error):
                failures.append(
                    TrackerFetchResult.Failure(url: url, reason: error.localizedDescription))
            }
        }

        let merged = Self.mergeTrackers(allBodies)
        return TrackerFetchResult(trackers: merged, failures: failures)
    }

    // MARK: - Tracker Probing

    /// Probes each tracker URL for reachability with bounded concurrency.
    ///
    /// HTTP/HTTPS trackers are probed with a `HEAD` request (retrying once with `GET` on a
    /// dropped/unparseable connection); UDP trackers are probed with a BEP-15 connect
    /// handshake; WS/WSS trackers stay `unknown`. `onStatusUpdate` is invoked as each probe
    /// finishes so the UI can update progressively.
    func probeTrackers(
        entries: [TrackerEntry],
        proxyHost: String? = nil,
        proxyPort: String? = nil,
        onStatusUpdate: @escaping @Sendable (String, TrackerProbeStatus) -> Void
    ) async {
        let gen = probeGeneration + 1
        probeGeneration = gen
        isProbing = true

        let client = buildProbeSession(proxyHost: proxyHost, proxyPort: proxyPort)
        defer {
            client.finishTasksAndInvalidate()
            if gen == probeGeneration {
                isProbing = false
            }
        }

        let urls = entries.map(\.url)
        let concurrencyLimit = min(Self.maxConcurrentProbes, urls.count)
        guard concurrencyLimit > 0 else { return }

        await withTaskGroup(of: (String, TrackerProbeStatus).self) { group in
            var nextIndex = 0

            while nextIndex < concurrencyLimit {
                guard gen == probeGeneration, !Task.isCancelled else {
                    group.cancelAll()
                    return
                }
                let url = urls[nextIndex]
                nextIndex += 1
                group.addTask {
                    let status = await Self.probeSingle(url: url, session: client)
                    return (url, status)
                }
            }

            for await (url, status) in group {
                guard gen == probeGeneration, !Task.isCancelled else {
                    group.cancelAll()
                    return
                }
                onStatusUpdate(url, status)

                if nextIndex < urls.count {
                    let nextURL = urls[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        let nextStatus = await Self.probeSingle(url: nextURL, session: client)
                        return (nextURL, nextStatus)
                    }
                }
            }
        }
    }

    /// Cancels any in-progress probe by bumping the generation counter.
    func cancelProbe() {
        probeGeneration += 1
        isProbing = false
    }

    // MARK: - BEP-15 UDP Connect Handshake

    /// Builds a BEP-15 UDP connect request: a 16-byte big-endian payload of
    /// `protocol_id (UInt64)`, `action (UInt32, 0 = connect)`, `transaction_id (UInt32)`.
    nonisolated static func makeUDPConnectPacket(transactionID: UInt32) -> Data {
        var data = Data(capacity: 16)
        var magic = udpProtocolMagic.bigEndian
        var action: UInt32 = 0
        var txID = transactionID.bigEndian
        withUnsafeBytes(of: &magic) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &action) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &txID) { data.append(contentsOf: $0) }
        return data
    }

    /// Validates a BEP-15 UDP connect response: it must be at least 16 bytes, carry
    /// action `0` at offset 0 and echo `expectedTransactionID` at offset 4 (both
    /// big-endian `UInt32`).
    nonisolated static func isValidUDPConnectResponse(
        _ data: Data, expectedTransactionID: UInt32
    ) -> Bool {
        guard data.count >= 16 else { return false }
        let action = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) }
        let txID = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }
        return UInt32(bigEndian: action) == 0 && UInt32(bigEndian: txID) == expectedTransactionID
    }

    // MARK: - Private

    /// Probes a single tracker URL. Supports HTTP, HTTPS, and UDP (BEP-15); other protocols return `.unknown`.
    private nonisolated static func probeSingle(
        url: String,
        session: URLSession
    ) async -> TrackerProbeStatus {
        switch TrackerEntry.parseProtocol(from: url).lowercased() {
        case "http", "https":
            return await probeHTTP(url: url, session: session)
        case "udp":
            return await probeUDP(url: url, timeoutSeconds: probeTimeoutSeconds)
        default:
            return .unknown
        }
    }

    /// Probes an HTTP/HTTPS tracker with `HEAD`, retrying once with `GET` when the tracker
    /// drops the connection or answers with an unparseable response (common for
    /// `HEAD`-hostile trackers). Any status below 500 counts as reachable.
    private nonisolated static func probeHTTP(
        url: String,
        session: URLSession
    ) async -> TrackerProbeStatus {
        guard let requestURL = URL(string: url) else {
            return .offline
        }

        var headRequest = URLRequest(url: requestURL, timeoutInterval: probeTimeoutSeconds)
        headRequest.httpMethod = "HEAD"

        do {
            let (_, response) = try await session.data(for: headRequest)
            return status(for: response)
        } catch let error as URLError
            where error.code == .networkConnectionLost || error.code == .cannotParseResponse
        {
            var getRequest = URLRequest(url: requestURL, timeoutInterval: probeTimeoutSeconds)
            getRequest.httpMethod = "GET"
            do {
                let (_, response) = try await session.data(for: getRequest)
                return status(for: response)
            } catch {
                return .offline
            }
        } catch {
            return .offline
        }
    }

    /// Maps an HTTP response onto a probe status: server errors are offline,
    /// anything else (including 4xx) still proves the tracker is reachable.
    private nonisolated static func status(for response: URLResponse) -> TrackerProbeStatus {
        guard let httpResponse = response as? HTTPURLResponse else {
            return .offline
        }
        return httpResponse.statusCode < 500 ? .online : .offline
    }

    private nonisolated static func probeUDP(
        url: String,
        timeoutSeconds: TimeInterval = probeTimeoutSeconds
    ) async -> TrackerProbeStatus {
        guard let components = URLComponents(string: url),
            let host = components.host, !host.isEmpty,
            let portInt = components.port,
            let port = UInt16(exactly: portInt), port > 0,
            let nwPort = NWEndpoint.Port(rawValue: port)
        else {
            return .offline
        }

        let transactionID = UInt32.random(in: 1...UInt32.max)
        let packet = makeUDPConnectPacket(transactionID: transactionID)
        let probe = UDPConnectProbe(
            host: NWEndpoint.Host(host),
            port: nwPort,
            packet: packet,
            expectedTransactionID: transactionID,
            timeoutSeconds: timeoutSeconds
        )

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                probe.start(continuation: continuation)
            }
        } onCancel: {
            probe.cancel()
        }
    }

    private func buildProbeSession(proxyHost: String? = nil, proxyPort: String? = nil) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = Self.probeTimeoutSeconds
        config.timeoutIntervalForResource = Self.probeTimeoutSeconds * 2
        Self.applyProxy(to: config, proxyHost: proxyHost, proxyPort: proxyPort)
        return URLSession(configuration: config)
    }

    private nonisolated func fetchSingle(urlString: String, session: URLSession) async throws
        -> String
    {
        // Append cache-busting timestamp like motrix-next does
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)
        let separator = urlString.contains("?") ? "&" : "?"
        let requestURLString = "\(urlString)\(separator)t=\(timestamp)"

        guard let url = URL(string: requestURLString) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "GET"

        let (data, response) = try await session.data(for: request)

        if let httpResponse = response as? HTTPURLResponse,
            !(200..<300).contains(httpResponse.statusCode)
        {
            throw URLError(.badServerResponse)
        }

        guard let body = String(data: data, encoding: .utf8) else {
            throw URLError(.cannotDecodeRawData)
        }

        return body
    }

    private func buildSession(proxyHost: String?, proxyPort: String?) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        Self.applyProxy(to: config, proxyHost: proxyHost, proxyPort: proxyPort)
        return URLSession(configuration: config)
    }

    /// Applies an optional HTTP/HTTPS proxy to a `URLSessionConfiguration`.
    /// Used by both tracker-list fetching and tracker probing.
    nonisolated static func applyProxy(
        to config: URLSessionConfiguration,
        proxyHost: String?,
        proxyPort: String?
    ) {
        guard let host = proxyHost, !host.isEmpty,
            let portStr = proxyPort, let port = Int(portStr), port > 0
        else {
            return
        }

        config.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable: true,
            kCFNetworkProxiesHTTPProxy: host,
            kCFNetworkProxiesHTTPPort: port,
            kCFNetworkProxiesHTTPSEnable: true,
            kCFNetworkProxiesHTTPSProxy: host,
            kCFNetworkProxiesHTTPSPort: port,
        ]
    }

    /// Merges multiple raw tracker list texts, splits by newlines,
    /// trims whitespace, removes empty lines, and deduplicates.
    nonisolated static func mergeTrackers(_ rawTexts: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        for text in rawTexts {
            let lines = text.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            for line in lines where !seen.contains(line) {
                seen.insert(line)
                result.append(line)
            }
        }

        return result
    }

    /// Validates whether a string is a valid HTTP/HTTPS URL
    /// suitable for use as a tracker source.
    nonisolated static func isValidTrackerSourceURL(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            !trimmed.contains(where: \.isWhitespace),
            let url = URL(string: trimmed),
            let scheme = url.scheme?.lowercased(),
            let host = url.host,
            !host.isEmpty
        else {
            return false
        }
        return scheme == "http" || scheme == "https"
    }
}

// MARK: - UDPConnectProbe

/// Runs a single BEP-15 UDP connect handshake on a dedicated serial queue,
/// guaranteeing its continuation resumes strictly once across completion, timeout, or cancellation.
private final class UDPConnectProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.maltex.native.tracker-udp-probe")
    private let connection: NWConnection
    private let packet: Data
    private let expectedTransactionID: UInt32
    private let timeoutSeconds: TimeInterval

    private var continuation: CheckedContinuation<TrackerProbeStatus, Never>?
    private var timeoutWorkItem: DispatchWorkItem?
    private var finished = false

    init(
        host: NWEndpoint.Host,
        port: NWEndpoint.Port,
        packet: Data,
        expectedTransactionID: UInt32,
        timeoutSeconds: TimeInterval
    ) {
        self.connection = NWConnection(host: host, port: port, using: .udp)
        self.packet = packet
        self.expectedTransactionID = expectedTransactionID
        self.timeoutSeconds = timeoutSeconds
    }

    func start(continuation: CheckedContinuation<TrackerProbeStatus, Never>) {
        queue.async {
            if self.finished {
                continuation.resume(returning: .offline)
                return
            }

            self.continuation = continuation

            let timeoutItem = DispatchWorkItem { [weak self] in
                self?.finishOnQueue(.offline)
            }
            self.timeoutWorkItem = timeoutItem
            self.queue.asyncAfter(deadline: .now() + self.timeoutSeconds, execute: timeoutItem)

            self.connection.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.sendConnectPacketOnQueue()
                case .failed, .cancelled:
                    self.finishOnQueue(.offline)
                default:
                    break
                }
            }

            self.connection.start(queue: self.queue)
        }
    }

    func cancel() {
        queue.async {
            self.finishOnQueue(.offline)
        }
    }

    private func sendConnectPacketOnQueue() {
        guard !finished else { return }
        connection.send(
            content: packet,
            completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                if error != nil {
                    self.finishOnQueue(.offline)
                    return
                }
                self.receiveConnectReplyOnQueue()
            }
        )
    }

    private func receiveConnectReplyOnQueue() {
        guard !finished else { return }
        connection.receiveMessage { [weak self] content, _, _, error in
            guard let self else { return }
            guard error == nil, let data = content else {
                self.finishOnQueue(.offline)
                return
            }
            let valid = TrackerService.isValidUDPConnectResponse(
                data,
                expectedTransactionID: self.expectedTransactionID
            )
            self.finishOnQueue(valid ? .online : .offline)
        }
    }

    private func finishOnQueue(_ status: TrackerProbeStatus) {
        guard !finished else { return }
        finished = true
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        let cont = continuation
        continuation = nil
        cont?.resume(returning: status)
    }
}
