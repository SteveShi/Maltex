import Foundation
import Network
import XCTest
@testable import Maltex

final class TrackerServiceTests: XCTestCase {

    func testIsValidTrackerSourceURLRejectsWhitespaceMissingHostAndUnsupportedSchemes() {
        XCTAssertTrue(TrackerService.isValidTrackerSourceURL("https://cf.trackerslist.com/best.txt"))
        XCTAssertTrue(TrackerService.isValidTrackerSourceURL("  http://example.com/trackers.txt  "))

        // macOS 14+ URL(string:) percent-encodes spaces by default; guard against internal whitespace.
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("https://example.com/my list.txt"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("https://"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("http://"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("udp://tracker.opentrackr.org:1337/announce"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL("javascript:alert(1)"))
        XCTAssertFalse(TrackerService.isValidTrackerSourceURL(""))
    }

    func testMergeTrackersDeduplicatesPreservingOrder() {
        let merged = TrackerService.mergeTrackers([
            "  udp://a.example:6969/announce\n\nhttps://b.example/announce  ",
            "https://b.example/announce\nhttp://c.example/announce\n",
        ])
        XCTAssertEqual(merged, [
            "udp://a.example:6969/announce",
            "https://b.example/announce",
            "http://c.example/announce",
        ])
    }

    func testTrackerEntryIsProbeableIncludesUDPAndExcludesWebSockets() {
        let entries = TrackerEntry.fromTrackerString(
            """
            http://tracker.example:6969/announce
            https://tracker.example/announce
            udp://tracker.example:1337/announce
            ws://tracker.example:8080/announce
            wss://tracker.openwebtorrent.com
            """
        )

        XCTAssertEqual(entries.map(\.isProbeable), [true, true, true, false, false])
    }

    func testUDPConnectPacketAndResponseValidation() {
        let txID: UInt32 = 0x1234_5678
        let packet = TrackerService.makeUDPConnectPacket(transactionID: txID)
        XCTAssertEqual(packet.count, 16)
        XCTAssertEqual(
            [UInt8](packet),
            [
                0x00, 0x00, 0x04, 0x17, 0x27, 0x10, 0x19, 0x80,
                0x00, 0x00, 0x00, 0x00,
                0x12, 0x34, 0x56, 0x78,
            ]
        )

        let validReply = Data([
            0x00, 0x00, 0x00, 0x00,
            0x12, 0x34, 0x56, 0x78,
            0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00, 0x11,
        ])
        XCTAssertTrue(TrackerService.isValidUDPConnectResponse(validReply, expectedTransactionID: txID))

        let wrongAction = Data([
            0x00, 0x00, 0x00, 0x03,
            0x12, 0x34, 0x56, 0x78,
            0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        ])
        XCTAssertFalse(TrackerService.isValidUDPConnectResponse(wrongAction, expectedTransactionID: txID))

        let wrongTx = Data([
            0x00, 0x00, 0x00, 0x00,
            0xDE, 0xAD, 0xBE, 0xEF,
            0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        ])
        XCTAssertFalse(TrackerService.isValidUDPConnectResponse(wrongTx, expectedTransactionID: txID))

        let truncated = Data([0x00, 0x00, 0x00, 0x00, 0x12, 0x34, 0x56, 0x78])
        XCTAssertFalse(TrackerService.isValidUDPConnectResponse(truncated, expectedTransactionID: txID))
    }

    func testInfoPlistAllowsArbitraryLoadsForHTTPTrackers() {
        let ats = Bundle(for: EngineManager.self)
            .object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        XCTAssertEqual(ats?["NSAllowsArbitraryLoads"] as? Bool, true)
    }

    @MainActor
    func testProbeTrackersUDPAndHTTPLocalhostIntegration() async throws {
        let validUDPServer = try await LocalUDPTrackerServer(replyAction: 0)
        defer { validUDPServer.stop() }

        let invalidUDPServer = try await LocalUDPTrackerServer(replyAction: 3)
        defer { invalidUDPServer.stop() }

        let http400Server = try await LocalHTTPResponseServer(
            statusLine: "HTTP/1.1 400 Bad Request",
            body: "d14:failure reason17:missing info_hashe"
        )
        defer { http400Server.stop() }

        let http503Server = try await LocalHTTPResponseServer(
            statusLine: "HTTP/1.1 503 Service Unavailable",
            body: "overloaded"
        )
        defer { http503Server.stop() }

        let validUDPURL = "udp://127.0.0.1:\(validUDPServer.port)/announce"
        let invalidUDPURL = "udp://127.0.0.1:\(invalidUDPServer.port)/announce"
        let http400URL = "http://127.0.0.1:\(http400Server.port)/announce"
        let http503URL = "http://127.0.0.1:\(http503Server.port)/announce"
        let wssURL = "wss://tracker.openwebtorrent.com"

        let entries = TrackerEntry.fromTrackerString(
            [validUDPURL, invalidUDPURL, http400URL, http503URL, wssURL].joined(separator: "\n")
        )

        let collector = ProbeResultCollector()
        let service = TrackerService()
        await service.probeTrackers(entries: entries) { url, status in
            collector.record(url: url, status: status)
        }

        let results = collector.snapshot()
        XCTAssertEqual(results[validUDPURL], .online)
        XCTAssertEqual(results[invalidUDPURL], .offline)
        XCTAssertEqual(results[http400URL], .online)
        XCTAssertEqual(results[http503URL], .offline)
        XCTAssertEqual(results[wssURL], .unknown)
    }
}

// MARK: - Localhost Integration Test Servers

private final class ProbeResultCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var results: [String: TrackerProbeStatus] = [:]

    func record(url: String, status: TrackerProbeStatus) {
        lock.lock()
        results[url] = status
        lock.unlock()
    }

    func snapshot() -> [String: TrackerProbeStatus] {
        lock.lock()
        defer { lock.unlock() }
        return results
    }
}

private final class LocalUDPTrackerServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.maltex.native.test-udp-server")
    private let listener: NWListener
    private let replyAction: UInt32
    private var didStart = false
    private(set) var port: UInt16 = 0

    init(replyAction: UInt32) async throws {
        self.replyAction = replyAction
        let params = NWParameters.udp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        self.listener = try NWListener(using: params)

        self.port = try await withCheckedThrowingContinuation { continuation in
            self.listener.stateUpdateHandler = { [weak self] state in
                guard let self, !self.didStart else { return }
                switch state {
                case .ready:
                    self.didStart = true
                    if let port = self.listener.port?.rawValue {
                        continuation.resume(returning: port)
                    } else {
                        continuation.resume(throwing: URLError(.cannotFindHost))
                    }
                case .failed(let error):
                    self.didStart = true
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            self.listener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }
            self.listener.start(queue: self.queue)
        }
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receiveMessage { [weak self] content, _, _, _ in
            guard let self, let data = content, data.count >= 16 else {
                connection.cancel()
                return
            }
            var reply = Data(capacity: 16)
            var action = self.replyAction.bigEndian
            withUnsafeBytes(of: &action) { reply.append(contentsOf: $0) }
            // Echo transaction ID from bytes 12..<16
            reply.append(data[12..<16])
            var connectionID = UInt64(0x0102_0304_0506_0708).bigEndian
            withUnsafeBytes(of: &connectionID) { reply.append(contentsOf: $0) }

            connection.send(
                content: reply,
                completion: .contentProcessed { _ in
                    connection.cancel()
                }
            )
        }
    }

    func stop() {
        listener.cancel()
    }
}

private final class LocalHTTPResponseServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.maltex.native.test-http-server")
    private let listener: NWListener
    private let responsePayload: Data
    private var didStart = false
    private(set) var port: UInt16 = 0

    init(statusLine: String, body: String) async throws {
        let bodyData = Data(body.utf8)
        let header =
            "\(statusLine)\r\nContent-Length: \(bodyData.count)\r\nConnection: close\r\n\r\n"
        var payload = Data(header.utf8)
        payload.append(bodyData)
        self.responsePayload = payload

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        self.listener = try NWListener(using: params)

        self.port = try await withCheckedThrowingContinuation { continuation in
            self.listener.stateUpdateHandler = { [weak self] state in
                guard let self, !self.didStart else { return }
                switch state {
                case .ready:
                    self.didStart = true
                    if let port = self.listener.port?.rawValue {
                        continuation.resume(returning: port)
                    } else {
                        continuation.resume(throwing: URLError(.cannotFindHost))
                    }
                case .failed(let error):
                    self.didStart = true
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            self.listener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }
            self.listener.start(queue: self.queue)
        }
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) {
            [weak self] _, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            connection.send(
                content: self.responsePayload,
                completion: .contentProcessed { _ in
                    connection.cancel()
                }
            )
        }
    }

    func stop() {
        listener.cancel()
    }
}
