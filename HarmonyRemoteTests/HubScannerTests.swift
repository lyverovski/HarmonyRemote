import Foundation
import Testing
@testable import HarmonyRemote

@Suite("Hub scanner")
struct HubScannerTests {
    private func ip(_ s: String) -> UInt32 { HubScanner.parseIPv4(s)! }

    @Test("should accept well-formed IPv4 addresses", arguments: ["192.168.1.20", "10.0.0.1", "172.16.254.254"])
    func acceptsValidIPv4(address: String) {
        #expect(HubScanner.isValidIPv4(address))
    }

    @Test("should reject anything that isn't a plain IPv4 address", arguments: [
        "", "192.168.1", "192.168.1.256", "192.168.1.1.1", "a.b.c.d", "192.168.01.1", " 192.168.1.1", "hub.local", "-1.0.0.0",
    ])
    func rejectsInvalidIPv4(address: String) {
        #expect(!HubScanner.isValidIPv4(address))
    }

    @Test("should list every host on a /24 except the network, broadcast and own address")
    func candidatesOnSlash24() {
        let hosts = HubScanner.candidateHosts(address: ip("192.168.1.50"), netmask: ip("255.255.255.0"))
        #expect(hosts.count == 253)
        #expect(hosts.first == "192.168.1.1")
        #expect(hosts.last == "192.168.1.254")
        #expect(!hosts.contains("192.168.1.50"))
        #expect(!hosts.contains("192.168.1.0"))
        #expect(!hosts.contains("192.168.1.255"))
    }

    @Test("should limit a larger network to the phone's own /24")
    func capsLargeNetworks() {
        let hosts = HubScanner.candidateHosts(address: ip("10.0.7.9"), netmask: ip("255.255.0.0"))
        #expect(hosts.count == 253)
        #expect(hosts.allSatisfy { $0.hasPrefix("10.0.7.") })
    }

    @Test("should list the hosts of a smaller subnet")
    func smallSubnet() {
        let hosts = HubScanner.candidateHosts(address: ip("192.168.1.130"), netmask: ip("255.255.255.248"))
        #expect(hosts == ["192.168.1.129", "192.168.1.131", "192.168.1.132", "192.168.1.133", "192.168.1.134"])
    }

    @Test("should read the hub ID from a provisioning response, as a number or a string")
    func parsesProvisionResponse() {
        let numeric = Data(#"{"msg":"OK","data":{"activeRemoteId":1234567,"discoveryServer":"https://svcs.myharmony.com/Discovery/Discovery.svc"},"code":"200"}"#.utf8)
        let text = Data(#"{"data":{"activeRemoteId":"123"}}"#.utf8)
        #expect(HubScanner.parseProvision(numeric)?.hubID == "1234567")
        #expect(HubScanner.parseProvision(numeric)?.domain == "svcs.myharmony.com")
        #expect(HubScanner.parseProvision(text)?.hubID == "123")
    }

    @Test("should fall back to the default domain when the Hub doesn't name one")
    func defaultDomain() {
        let data = Data(#"{"data":{"activeRemoteId":1}}"#.utf8)
        #expect(HubScanner.parseProvision(data)?.domain == "svcs.myharmony.com")
    }

    @Test("should reject responses that aren't from a Harmony Hub", arguments: [
        "", "<html></html>", #"{"data":{}}"#, #"{"error":"nope"}"#,
    ])
    func rejectsNonHubResponses(body: String) {
        #expect(HubScanner.parseProvision(Data(body.utf8)) == nil)
    }
}
