import Foundation

struct PeerInfo: Identifiable, Codable, Hashable, Sendable {
    let peerId: String
    let ip: String
    let port: Int
    let bitfield: String
    let amChoking: Bool
    let peerChoking: Bool
    let downloadSpeed: Int64
    let uploadSpeed: Int64
    let seeder: Bool
    /// aria2-next v3 直接提供的客户端名称，标准 aria2c 不返回该字段。
    let peerClientName: String?

    var id: String { "\(ip):\(port)" }

    var endpoint: String {
        ip.contains(":") ? "[\(ip)]:\(port)" : "\(ip):\(port)"
    }

    var parsedClientName: String? {
        if let name = peerClientName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return PeerIDParser.parse(percentEncodedPeerId: peerId)
    }

    init(
        peerId: String,
        ip: String,
        port: Int,
        bitfield: String,
        amChoking: Bool,
        peerChoking: Bool,
        downloadSpeed: Int64,
        uploadSpeed: Int64,
        seeder: Bool,
        peerClientName: String? = nil
    ) {
        self.peerId = peerId
        self.ip = ip
        self.port = port
        self.bitfield = bitfield
        self.amChoking = amChoking
        self.peerChoking = peerChoking
        self.downloadSpeed = downloadSpeed
        self.uploadSpeed = uploadSpeed
        self.seeder = seeder
        self.peerClientName = peerClientName
    }

    enum CodingKeys: String, CodingKey {
        case peerId, ip, port, bitfield, amChoking, peerChoking, downloadSpeed, uploadSpeed, seeder
        case peerClientName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        peerId = (try? container.decode(String.self, forKey: .peerId)) ?? ""
        ip = (try? container.decode(String.self, forKey: .ip)) ?? ""
        bitfield = (try? container.decode(String.self, forKey: .bitfield)) ?? ""

        if let str = try? container.decode(String.self, forKey: .port) {
            port = Int(str) ?? 0
        } else {
            port = (try? container.decode(Int.self, forKey: .port)) ?? 0
        }

        downloadSpeed = Self.decodeInt64(from: container, forKey: .downloadSpeed)
        uploadSpeed = Self.decodeInt64(from: container, forKey: .uploadSpeed)
        amChoking = Self.decodeBool(from: container, forKey: .amChoking)
        peerChoking = Self.decodeBool(from: container, forKey: .peerChoking)
        seeder = Self.decodeBool(from: container, forKey: .seeder)
        peerClientName = try? container.decodeIfPresent(String.self, forKey: .peerClientName)
    }

    private static func decodeInt64(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Int64 {
        if let str = try? container.decode(String.self, forKey: key) {
            return Int64(str) ?? 0
        }
        return (try? container.decode(Int64.self, forKey: key)) ?? 0
    }

    private static func decodeBool(
        from container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Bool {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let string = try? container.decode(String.self, forKey: key) {
            return string.lowercased() == "true"
        }
        return false
    }
}

struct FileServerGroup: Codable, Hashable, Sendable {
    let index: String
    let servers: [ServerConnectionInfo]
}

struct ServerConnectionInfo: Identifiable, Codable, Hashable, Sendable {
    let uri: String
    let currentUri: String
    let downloadSpeed: Int64

    var id: String { "\(currentUri)|\(uri)" }

    var displayURL: String {
        currentUri.isEmpty ? uri : currentUri
    }

    var hostLabel: String {
        if let url = URL(string: displayURL), let host = url.host, !host.isEmpty {
            return host
        }
        return displayURL
    }

    init(uri: String, currentUri: String, downloadSpeed: Int64) {
        self.uri = uri
        self.currentUri = currentUri
        self.downloadSpeed = downloadSpeed
    }

    enum CodingKeys: String, CodingKey {
        case uri, currentUri, downloadSpeed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uri = (try? container.decode(String.self, forKey: .uri)) ?? ""
        currentUri = (try? container.decode(String.self, forKey: .currentUri)) ?? ""
        if let str = try? container.decode(String.self, forKey: .downloadSpeed) {
            downloadSpeed = Int64(str) ?? 0
        } else {
            downloadSpeed = (try? container.decode(Int64.self, forKey: .downloadSpeed)) ?? 0
        }
    }
}

struct TrackerTierGroup: Identifiable, Hashable, Sendable {
    let id: String
    let tierNumber: Int?
    let isRuntime: Bool
    let urls: [String]
}

enum PeerIDParser {
    private static let azureusClients: [String: String] = [
        "A2": "aria2",
        "AZ": "Vuze",
        "BC": "BitComet",
        "BD": "Baidu",
        "BI": "BiglyBT",
        "BT": "BitTorrent",
        "DE": "Deluge",
        "FD": "Free Download Manager",
        "GT": "go.torrent",
        "KT": "KTorrent",
        "LT": "libtorrent",
        "lt": "libTorrent",
        "MO": "MonoTorrent",
        "MT": "MoonlightTorrent",
        "PB": "PicoTorrent",
        "PI": "PikTorrent",
        "qB": "qBittorrent",
        "QD": "QQDownload",
        "RN": "rqbit",
        "SD": "迅雷",
        "TI": "Tixati",
        "TR": "Transmission",
        "UM": "µTorrent Mac",
        "UT": "µTorrent",
        "UW": "µTorrent Web",
        "WW": "WebTorrent",
        "XF": "Xfplay",
        "XL": "迅雷",
    ]

    static func parse(percentEncodedPeerId raw: String) -> String? {
        let bytes = percentDecodeToBytes(raw)
        guard !bytes.isEmpty else { return nil }

        // Azureus-style: -XX1234-
        if bytes.count >= 8, bytes[0] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") {
            let code = String(bytes: bytes[1...2], encoding: .ascii) ?? ""
            let versionBytes = Array(bytes[3...6])
            if let name = azureusClients[code] {
                let version = formatAzureusVersion(versionBytes)
                return version.isEmpty ? name : "\(name) \(version)"
            }
        }

        // aria2/x.y.z or A2-x-y-z
        if let asciiPrefix = leadingPrintableASCII(from: bytes) {
            if asciiPrefix.lowercased().hasPrefix("aria2/") {
                let rest = asciiPrefix.dropFirst(6)
                let version = rest.split(separator: "-").first.map(String.init) ?? String(rest)
                return version.isEmpty ? "aria2" : "aria2 \(version)"
            }
            if asciiPrefix.hasPrefix("A2-") {
                let parts = asciiPrefix.dropFirst(3).split(separator: "-").prefix(3)
                if !parts.isEmpty {
                    return "aria2 \(parts.joined(separator: "."))"
                }
            }
            if asciiPrefix.hasPrefix("exbc") || asciiPrefix.hasPrefix("FUTB") {
                return "BitComet"
            }
            if asciiPrefix.hasPrefix("M"), bytes.count >= 8, bytes[7] == UInt8(ascii: "-") {
                let version = asciiPrefix.dropFirst().prefix(6)
                    .split(separator: "-")
                    .filter { !$0.isEmpty }
                    .joined(separator: ".")
                return version.isEmpty ? "Mainline" : "Mainline \(version)"
            }
            let cleaned = asciiPrefix.trimmingCharacters(in: CharacterSet(charactersIn: "-_ "))
            if cleaned.count >= 3 {
                return String(cleaned.prefix(20))
            }
        }

        return nil
    }

    private static func percentDecodeToBytes(_ raw: String) -> [UInt8] {
        var result: [UInt8] = []
        let utf8 = Array(raw.utf8)
        result.reserveCapacity(utf8.count)
        var i = 0
        while i < utf8.count {
            if utf8[i] == UInt8(ascii: "%"), i + 2 < utf8.count,
               let hi = hexValue(utf8[i + 1]), let lo = hexValue(utf8[i + 2]) {
                result.append((hi << 4) | lo)
                i += 3
            } else {
                result.append(utf8[i])
                i += 1
            }
        }
        return result
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            return byte - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"):
            return byte - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"):
            return byte - UInt8(ascii: "A") + 10
        default:
            return nil
        }
    }

    private static func formatAzureusVersion(_ bytes: [UInt8]) -> String {
        guard bytes.count == 4 else { return "" }
        let chars = bytes.map { Character(UnicodeScalar($0)) }
        let numericTokens: [String] = chars.compactMap { ch in
            if ch.isNumber {
                return String(ch)
            }
            if let ascii = ch.asciiValue, ascii >= UInt8(ascii: "A"), ascii <= UInt8(ascii: "F") {
                return String(Int(ascii - UInt8(ascii: "A")) + 10)
            }
            return nil
        }
        guard numericTokens.count >= 3 else { return "" }
        if numericTokens.count == 4 && numericTokens[3] == "0" {
            return numericTokens.prefix(3).joined(separator: ".")
        }
        return numericTokens.joined(separator: ".")
    }

    private static func leadingPrintableASCII(from bytes: [UInt8]) -> String? {
        var collected: [UInt8] = []
        for byte in bytes {
            let isPrintable = (byte >= 0x20 && byte <= 0x7E)
            if !isPrintable { break }
            collected.append(byte)
            if collected.count >= 24 { break }
        }
        guard !collected.isEmpty else { return nil }
        return String(bytes: collected, encoding: .ascii)
    }
}

enum BitfieldUtil {
    static func completedPieceCount(bitfield: String?, numPieces: Int) -> Int {
        guard let bitfield, !bitfield.isEmpty, numPieces > 0 else { return 0 }
        var completed = 0
        var bitIndex = 0

        for byte in bitfield.utf8 {
            guard let nibble = hexNibble(byte) else { continue }
            for shift in stride(from: 3, through: 0, by: -1) {
                if bitIndex >= numPieces {
                    return completed
                }
                if (nibble & (1 << shift)) != 0 {
                    completed += 1
                }
                bitIndex += 1
            }
        }
        return completed
    }

    static func completionFraction(bitfield: String?, numPieces: Int) -> Double {
        guard numPieces > 0 else { return 0.0 }
        let count = completedPieceCount(bitfield: bitfield, numPieces: numPieces)
        return min(max(Double(count) / Double(numPieces), 0.0), 1.0)
    }

    static func peerCompletionFraction(
        peerBitfield: String?,
        numPieces: Int?,
        seeder: Bool
    ) -> Double {
        if seeder { return 1.0 }
        guard let peerBitfield, !peerBitfield.isEmpty else { return 0.0 }
        if let numPieces, numPieces > 0 {
            return completionFraction(bitfield: peerBitfield, numPieces: numPieces)
        }
        let validHexCount = peerBitfield.utf8.reduce(0) { acc, byte in
            acc + (hexNibble(byte) != nil ? 1 : 0)
        }
        let totalBits = validHexCount * 4
        guard totalBits > 0 else { return 0.0 }
        return completionFraction(bitfield: peerBitfield, numPieces: totalBits)
    }

    static func sampledFillRatios(
        bitfield: String?,
        numPieces: Int,
        bucketCount: Int
    ) -> [Double] {
        guard numPieces > 0, bucketCount > 0 else { return [] }
        guard let bitfield, !bitfield.isEmpty else {
            return Array(repeating: 0.0, count: bucketCount)
        }

        let nibbles: [UInt8] = bitfield.utf8.compactMap { hexNibble($0) }
        guard !nibbles.isEmpty else {
            return Array(repeating: 0.0, count: bucketCount)
        }

        func isPieceSet(_ pieceIndex: Int) -> Bool {
            let nibbleIndex = pieceIndex >> 2
            guard nibbleIndex < nibbles.count else { return false }
            let shift = 3 - (pieceIndex & 3)
            return (nibbles[nibbleIndex] & (1 << shift)) != 0
        }

        var ratios = Array(repeating: 0.0, count: bucketCount)
        for bucket in 0..<bucketCount {
            let start = (bucket * numPieces) / bucketCount
            let end = max(start + 1, ((bucket + 1) * numPieces) / bucketCount)
            let clampedEnd = min(end, numPieces)
            guard start < clampedEnd else { continue }
            var hits = 0
            for piece in start..<clampedEnd where isPieceSet(piece) {
                hits += 1
            }
            ratios[bucket] = Double(hits) / Double(clampedEnd - start)
        }
        return ratios
    }

    private static func hexNibble(_ byte: UInt8) -> UInt8? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            return byte - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"):
            return byte - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"):
            return byte - UInt8(ascii: "A") + 10
        default:
            return nil
        }
    }
}

enum TrackerURLFormatter {
    static func protocolTag(for urlString: String) -> String {
        guard let scheme = URL(string: urlString)?.scheme?.uppercased(), !scheme.isEmpty else {
            return "TRACKER"
        }
        return scheme
    }

    static func mergedTrackers(
        announceList: [[String]]?,
        runtimeOptionTracker: String?
    ) -> [TrackerTierGroup] {
        var seen = Set<String>()
        var groups: [TrackerTierGroup] = []

        for (index, tier) in (announceList ?? []).enumerated() {
            var uniqueTierURLs: [String] = []
            for raw in tier {
                let url = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !url.isEmpty, seen.insert(url).inserted else { continue }
                uniqueTierURLs.append(url)
            }
            if !uniqueTierURLs.isEmpty {
                let tierNumber = index + 1
                groups.append(
                    TrackerTierGroup(
                        id: "tier-\(tierNumber)",
                        tierNumber: tierNumber,
                        isRuntime: false,
                        urls: uniqueTierURLs
                    )
                )
            }
        }

        if let runtimeOptionTracker, !runtimeOptionTracker.isEmpty {
            let runtimeURLs = runtimeOptionTracker
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }

            if !runtimeURLs.isEmpty {
                groups.append(
                    TrackerTierGroup(
                        id: "runtime",
                        tierNumber: nil,
                        isRuntime: true,
                        urls: runtimeURLs
                    )
                )
            }
        }

        return groups
    }
}
