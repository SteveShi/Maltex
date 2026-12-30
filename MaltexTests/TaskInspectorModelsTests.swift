import XCTest
@testable import Maltex

final class TaskInspectorModelsTests: XCTestCase {

    func testDecodePeerInfoFromAria2Strings() throws {
        let json = """
        {
            "peerId": "-qB4650-xxxxxxxxxxxx",
            "ip": "203.0.113.42",
            "port": "51413",
            "bitfield": "f0",
            "amChoking": "false",
            "peerChoking": "true",
            "downloadSpeed": "131072",
            "uploadSpeed": "32768",
            "seeder": "false"
        }
        """.data(using: .utf8)!

        let peer = try JSONDecoder().decode(PeerInfo.self, from: json)
        XCTAssertEqual(peer.ip, "203.0.113.42")
        XCTAssertEqual(peer.port, 51413)
        XCTAssertEqual(peer.endpoint, "203.0.113.42:51413")
        XCTAssertFalse(peer.amChoking)
        XCTAssertTrue(peer.peerChoking)
        XCTAssertEqual(peer.downloadSpeed, 131_072)
        XCTAssertEqual(peer.uploadSpeed, 32_768)
        XCTAssertFalse(peer.seeder)
        XCTAssertEqual(peer.parsedClientName, "qBittorrent 4.6.5")
    }

    func testPeerInfoPrefersNativePeerClientNameOverPeerIDParser() throws {
        let json = """
        {
            "peerId": "-qB4650-xxxxxxxxxxxx",
            "peerClientName": "libtorrent 2.1.1",
            "ip": "198.51.100.7",
            "port": "6881",
            "bitfield": "ff",
            "amChoking": "false",
            "peerChoking": "false",
            "downloadSpeed": "1024",
            "uploadSpeed": "512",
            "seeder": "true"
        }
        """.data(using: .utf8)!

        let peer = try JSONDecoder().decode(PeerInfo.self, from: json)
        XCTAssertEqual(peer.peerClientName, "libtorrent 2.1.1")
        XCTAssertEqual(peer.parsedClientName, "libtorrent 2.1.1")
    }

    func testIPv6PeerEndpointFormatting() {
        let peer = PeerInfo(
            peerId: "-TR3000-123456789012",
            ip: "2001:db8::1",
            port: 6881,
            bitfield: "ff",
            amChoking: true,
            peerChoking: false,
            downloadSpeed: 0,
            uploadSpeed: 0,
            seeder: true
        )
        XCTAssertEqual(peer.endpoint, "[2001:db8::1]:6881")
        XCTAssertEqual(peer.parsedClientName, "Transmission 3.0.0")
    }

    func testPeerIDParserKnownClientsAndFallback() {
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "-qB4650-abcdef123456"), "qBittorrent 4.6.5")
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "-TR4050-abcdef123456"), "Transmission 4.0.5")
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "-UT3550-abcdef123456"), "µTorrent 3.5.5")
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "-XL0012-abcdef123456"), "迅雷 0.0.1.2")
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "aria2%2F1%2E37%2E0-%01%02"), "aria2 1.37.0")
        XCTAssertEqual(PeerIDParser.parse(percentEncodedPeerId: "A2-1-37-0-%00%ff"), "aria2 1.37.0")
        XCTAssertNil(PeerIDParser.parse(percentEncodedPeerId: "%00%01%ff%fe"))
        XCTAssertNil(PeerIDParser.parse(percentEncodedPeerId: ""))
    }

    func testBitfieldUtilIgnoresTrailingPaddingBits() {
        // 0xff = 11111111, but with only 5 pieces total only 5 bits are valid.
        XCTAssertEqual(BitfieldUtil.completedPieceCount(bitfield: "ff", numPieces: 5), 5)
        XCTAssertEqual(BitfieldUtil.completionFraction(bitfield: "ff", numPieces: 5), 1.0, accuracy: 0.0001)

        // 0xa0 = 1010_0000 -> 2 pieces set out of 8.
        XCTAssertEqual(BitfieldUtil.completedPieceCount(bitfield: "a0", numPieces: 8), 2)
        XCTAssertEqual(BitfieldUtil.completionFraction(bitfield: "a0", numPieces: 8), 0.25, accuracy: 0.0001)
    }

    func testBitfieldUtilPeerCompletionAndSampling() {
        XCTAssertEqual(
            BitfieldUtil.peerCompletionFraction(peerBitfield: "00", numPieces: 10, seeder: true),
            1.0,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            BitfieldUtil.peerCompletionFraction(peerBitfield: "f0", numPieces: nil, seeder: false),
            0.5,
            accuracy: 0.0001
        )

        // 8 pieces: first 4 set (0xf0), 2 buckets -> [1.0, 0.0]
        let ratios = BitfieldUtil.sampledFillRatios(bitfield: "f0", numPieces: 8, bucketCount: 2)
        XCTAssertEqual(ratios.count, 2)
        XCTAssertEqual(ratios[0], 1.0, accuracy: 0.0001)
        XCTAssertEqual(ratios[1], 0.0, accuracy: 0.0001)
    }

    func testDecodeServerConnectionInfo() throws {
        let json = """
        [
            {
                "index": "1",
                "servers": [
                    {
                        "uri": "https://example.com/file.dmg",
                        "currentUri": "https://cdn.example.net/releases/file.dmg",
                        "downloadSpeed": "524288"
                    }
                ]
            }
        ]
        """.data(using: .utf8)!

        let groups = try JSONDecoder().decode([FileServerGroup].self, from: json)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].servers.count, 1)
        XCTAssertEqual(groups[0].servers[0].hostLabel, "cdn.example.net")
        XCTAssertEqual(groups[0].servers[0].downloadSpeed, 524_288)
    }

    func testTrackerURLFormatterMergesAndDeduplicates() {
        let groups = TrackerURLFormatter.mergedTrackers(
            announceList: [
                ["udp://tracker.a.com:6969/announce", "udp://tracker.a.com:6969/announce"],
                ["https://tracker.b.com/announce"]
            ],
            runtimeOptionTracker: "udp://tracker.a.com:6969/announce,wss://tracker.c.com/ws"
        )

        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups[0].tierNumber, 1)
        XCTAssertEqual(groups[0].urls, ["udp://tracker.a.com:6969/announce"])
        XCTAssertEqual(groups[1].tierNumber, 2)
        XCTAssertEqual(groups[1].urls, ["https://tracker.b.com/announce"])
        XCTAssertTrue(groups[2].isRuntime)
        XCTAssertEqual(groups[2].urls, ["wss://tracker.c.com/ws"])
        XCTAssertEqual(TrackerURLFormatter.protocolTag(for: "udp://tracker.a.com:6969/announce"), "UDP")
        XCTAssertEqual(TrackerURLFormatter.protocolTag(for: "wss://tracker.c.com/ws"), "WSS")
    }
}
