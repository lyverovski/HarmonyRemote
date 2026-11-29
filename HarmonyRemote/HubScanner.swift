import Foundation

/// A Harmony Hub that answered on the local network.
struct FoundHub: Identifiable, Hashable {
    var id: String { host }
    let host: String
    let hubID: String
}

/// Finds Harmony Hubs by probing every address on the phone's Wi-Fi subnet.
///
/// Hubs don't advertise over Bonjour, and Logitech's own discovery uses UDP
/// broadcast, which iOS only allows with Apple's multicast entitlement. A unicast
/// sweep of port 8088 only needs the Local Network permission.
enum HubScanner {
    static let port = 8088
    static let defaultDomain = "svcs.myharmony.com"

    // MARK: - Scan

    /// Probes the phone's /24 (or smaller) subnet and returns every Hub that answers.
    /// Empty addresses time out rather than refuse, so a full /24 takes about 4 seconds.
    static func scan(concurrency: Int = 64) async -> [FoundHub] {
        guard let (address, netmask) = wifiIPv4() else { return [] }
        let hosts = candidateHosts(address: address, netmask: netmask)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1
        config.timeoutIntervalForResource = 1.5
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        return await withTaskGroup(of: FoundHub?.self) { group in
            var found: [FoundHub] = []
            var next = hosts.makeIterator()
            // Keep at most `concurrency` probes in flight.
            for _ in 0..<concurrency {
                guard let host = next.next() else { break }
                group.addTask { await probe(host, session: session) }
            }
            while let result = await group.next() {
                if let result { found.append(result) }
                if let host = next.next() {
                    group.addTask { await probe(host, session: session) }
                }
            }
            return found.sorted { (parseIPv4($0.host) ?? 0) < (parseIPv4($1.host) ?? 0) }
        }
    }

    /// Asks one address for its provisioning info. Returns nil unless it's a Hub.
    static func probe(_ host: String, session: URLSession) async -> FoundHub? {
        do {
            let (data, _) = try await session.data(for: provisionRequest(host: host))
            guard let info = parseProvision(data) else { return nil }
            return FoundHub(host: host, hubID: info.hubID)
        } catch {
            return nil // Nothing listening, or not a Hub.
        }
    }

    // MARK: - Provisioning

    /// The first step of the Hub protocol. The odd "id " key (with a trailing
    /// space) is what the Hub expects.
    static func provisionRequest(host: String, timeout: TimeInterval = 1) -> URLRequest {
        var req = URLRequest(url: URL(string: "http://\(host):\(port)/")!)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("http://sl.dhg.myharmony.com", forHTTPHeaderField: "Origin")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("utf-8", forHTTPHeaderField: "Accept-Charset")
        req.httpBody = Data(#"{"id ":1,"cmd":"setup.account?getProvisionInfo","params":{}}"#.utf8)
        return req
    }

    /// Reads the hub ID and WebSocket domain from a provisioning response.
    static func parseProvision(_ data: Data) -> (hubID: String, domain: String)? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = obj["data"] as? [String: Any] else { return nil }
        let hubID: String
        switch d["activeRemoteId"] {
        case let s as String where !s.isEmpty: hubID = s
        case let n as NSNumber: hubID = n.stringValue
        default: return nil
        }
        var domain = defaultDomain
        if let s = d["discoveryServer"] as? String, let u = URL(string: s), let host = u.host {
            domain = u.port.map { "\(host):\($0)" } ?? host
        }
        return (hubID, domain)
    }

    // MARK: - Addresses

    /// True for a dotted-quad IPv4 address with no leading zeros or extra characters.
    static func isValidIPv4(_ s: String) -> Bool { parseIPv4(s) != nil }

    /// Parses a dotted-quad IPv4 address into a host-order integer.
    static func parseIPv4(_ s: String) -> UInt32? {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy(\.isASCII), part.allSatisfy(\.isNumber),
                  part == "0" || !part.hasPrefix("0"),
                  let octet = UInt32(part), octet <= 255 else { return nil }
            value = value << 8 | octet
        }
        return value
    }

    static func format(_ ip: UInt32) -> String {
        "\(ip >> 24 & 0xff).\(ip >> 16 & 0xff).\(ip >> 8 & 0xff).\(ip & 0xff)"
    }

    /// Every usable host on the subnet except our own address. Networks larger than
    /// a /24 are narrowed to our own /24 to keep the scan to a couple of seconds.
    static func candidateHosts(address: UInt32, netmask: UInt32) -> [String] {
        let mask = max(netmask, 0xffff_ff00)
        let network = address & mask
        let broadcast = network | ~mask
        guard broadcast > network + 1 else { return [] }
        return (network + 1..<broadcast).filter { $0 != address }.map(format)
    }

    /// The phone's IPv4 address and netmask on Wi-Fi (en0), in host order.
    static func wifiIPv4() -> (address: UInt32, netmask: UInt32)? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard String(cString: ifa.ifa_name) == "en0",
                  let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  let mask = ifa.ifa_netmask else { continue }
            let a = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            let m = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            return (UInt32(bigEndian: a), UInt32(bigEndian: m))
        }
        return nil
    }
}
