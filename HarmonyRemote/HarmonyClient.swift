import Foundation
import SwiftUI

enum HarmonyError: LocalizedError {
    case notConnected, timeout, badResponse

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Not connected to the Hub."
        case .timeout: return "The Hub didn't answer."
        case .badResponse: return "The Hub sent something unexpected."
        }
    }
}

/// Talks to the Harmony Hub's local WebSocket API (port 8088).
/// Message formats mirror the open-source `aioharmony` library.
@MainActor
final class HarmonyClient: ObservableObject {
    enum State: Equatable {
        case disconnected, connecting, connected
        /// No Hub address saved yet: the user needs to scan or enter one.
        case needsHub
        case failed(String)
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var activities: [Activity] = []
    @Published private(set) var currentActivityID: String?
    @Published private(set) var startingActivityID: String?
    /// The Hub's IP address, saved on the phone. nil until one is found or entered.
    @Published private(set) var host: String?

    private static let hostKey = "hubHost"

    private let engine = "vnd.logitech.harmony/vnd.logitech.harmony.engine"
    private let session: URLSession
    private var socket: URLSessionWebSocketTask?
    private var hubID: String?
    private var pending: [String: CheckedContinuation<[String: Any], Error>] = [:]
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        session = URLSession(configuration: config)
        host = UserDefaults.standard.string(forKey: Self.hostKey).flatMap { HubScanner.isValidIPv4($0) ? $0 : nil }
    }

    var currentActivity: Activity? {
        activities.first { $0.id == currentActivityID }
    }

    // MARK: - Connection

    func connect() {
        guard state != .connecting, state != .connected else { return }
        reconnectTask?.cancel()
        guard host != nil else { state = .needsHub; return }
        state = .connecting
        Task { await doConnect() }
    }

    func disconnect() {
        reconnectTask?.cancel()
        teardown(error: HarmonyError.notConnected)
        state = host == nil ? .needsHub : .disconnected
    }

    /// Saves a new Hub address and reconnects to it. Ignores anything that isn't an IPv4 address.
    func setHub(_ newHost: String) {
        guard HubScanner.isValidIPv4(newHost) else { return }
        UserDefaults.standard.set(newHost, forKey: Self.hostKey)
        host = newHost
        disconnect()
        activities = []
        currentActivityID = nil
        startingActivityID = nil
        connect()
    }

    private func doConnect() async {
        do {
            guard let host else { throw HarmonyError.notConnected }
            let info = try await provisionInfo(host: host)
            hubID = info.hubID

            var comps = URLComponents()
            comps.scheme = "ws"
            comps.host = host
            comps.port = HubScanner.port
            comps.path = "/"
            comps.queryItems = [
                URLQueryItem(name: "domain", value: info.domain),
                URLQueryItem(name: "hubId", value: info.hubID),
            ]
            guard let url = comps.url else { throw HarmonyError.badResponse }

            let task = session.webSocketTask(with: url)
            socket = task
            task.resume()
            startReceiving(task)
            startPinging(task)

            try await refreshConfig()
            try await refreshCurrentActivity()
            state = .connected
        } catch {
            teardown(error: error)
            state = .failed(error.localizedDescription)
            scheduleReconnect()
        }
    }

    /// Step 1: ask the Hub for its ID and WebSocket domain over plain HTTP.
    private func provisionInfo(host: String) async throws -> (hubID: String, domain: String) {
        let (data, _) = try await session.data(for: HubScanner.provisionRequest(host: host, timeout: 6))
        guard let info = HubScanner.parseProvision(data) else { throw HarmonyError.badResponse }
        return info
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self else { return }
            if case .failed = self.state { self.state = .disconnected; self.connect() }
        }
    }

    private func teardown(error: Error) {
        receiveTask?.cancel(); receiveTask = nil
        pingTask?.cancel(); pingTask = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        let waiting = pending
        pending.removeAll()
        waiting.values.forEach { $0.resume(throwing: error) }
    }

    private func socketClosed(_ task: URLSessionWebSocketTask, _ error: Error) {
        guard task === socket else { return }
        teardown(error: error)
        state = .failed(error.localizedDescription)
        scheduleReconnect()
    }

    // MARK: - Receive

    private func startReceiving(_ task: URLSessionWebSocketTask) {
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    var text: String?
                    switch message {
                    case .string(let s): text = s
                    case .data(let d): text = String(data: d, encoding: .utf8)
                    @unknown default: text = nil
                    }
                    if let text,
                       let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] {
                        self?.handle(obj)
                    }
                } catch {
                    self?.socketClosed(task, error)
                    return
                }
            }
        }
    }

    private func startPinging(_ task: URLSessionWebSocketTask) {
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                if Task.isCancelled { return }
                task.sendPing { error in
                    if let error { Task { @MainActor in self?.socketClosed(task, error) } }
                }
            }
        }
    }

    private func handle(_ obj: [String: Any]) {
        // Reply to a request we're waiting on. Code 100 = "still working".
        if let id = obj["id"] as? String, let cont = pending[id] {
            if let code = obj["code"] as? Int, code == 100 { return }
            pending.removeValue(forKey: id)
            cont.resume(returning: obj)
            return
        }

        let data = obj["data"] as? [String: Any]

        if (obj["type"] as? String) == "connect.stateDigest?notify" {
            let status = data?["activityStatus"] as? Int
            let activityID = Self.string(data?["activityId"])
            switch status ?? -1 {
            case 0:
                currentActivityID = "-1"
                startingActivityID = nil
            case 1, 2:
                if let activityID { startingActivityID = activityID }
            default:
                if let activityID, activityID != "-1" {
                    currentActivityID = activityID
                    startingActivityID = nil
                }
            }
        } else if (obj["type"] as? String) == "harmony.engine?startActivityFinished" {
            if let activityID = Self.string(data?["activityId"]) {
                currentActivityID = activityID
                startingActivityID = nil
            }
        } else if (obj["cmd"] as? String) == "harmony.engine?startActivity",
                  (obj["code"] as? Int) == 200 {
            startingActivityID = nil
            Task { try? await refreshCurrentActivity() }
        }
    }

    // MARK: - Requests

    private func request(_ cmd: String, params: [String: Any]) async throws -> [String: Any] {
        let id = UUID().uuidString
        return try await withCheckedThrowingContinuation { cont in
            pending[id] = cont
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                self?.expire(id)
            }
            sendNow(id: id, cmd: cmd, params: params) { [weak self] error in
                self?.failPending(id, error)
            }
        }
    }

    private func expire(_ id: String) {
        pending.removeValue(forKey: id)?.resume(throwing: HarmonyError.timeout)
    }

    private func failPending(_ id: String, _ error: Error) {
        pending.removeValue(forKey: id)?.resume(throwing: error)
    }

    /// Queue a message on the socket. Messages are written in the order this is called.
    private func sendNow(id: String, cmd: String, params: [String: Any],
                         onError: ((Error) -> Void)? = nil) {
        guard let socket, let hubID else { onError?(HarmonyError.notConnected); return }
        let payload: [String: Any] = [
            "hubId": hubID,
            "timeout": 5,
            "hbus": ["cmd": cmd, "id": id, "params": params],
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload,
                                                     options: [.withoutEscapingSlashes]) else {
            onError?(HarmonyError.badResponse); return
        }
        socket.send(.string(String(decoding: data, as: UTF8.self))) { error in
            if let error { Task { @MainActor in onError?(error) } }
        }
    }

    private func refreshConfig() async throws {
        let r = try await request("\(engine)?config", params: ["verb": "get", "format": "json"])
        guard (r["code"] as? Int) == 200,
              let d = r["data"] as? [String: Any],
              let list = d["activity"] as? [[String: Any]] else { throw HarmonyError.badResponse }
        activities = list.compactMap { a in
            guard let label = a["label"] as? String, let id = Self.string(a["id"]) else { return nil }
            guard id != "-1", !HubConfig.hiddenActivityIDs.contains(id) else { return nil }
            return Activity(id: id, label: label)
        }
    }

    private func refreshCurrentActivity() async throws {
        let r = try await request("\(engine)?getCurrentActivity", params: ["verb": "get", "format": "json"])
        if (r["code"] as? Int) == 200,
           let d = r["data"] as? [String: Any],
           let id = Self.string(d["result"]) {
            currentActivityID = id
        }
    }

    // MARK: - Actions

    /// Start an activity by ID. Use "-1" to power everything off.
    func start(_ activityID: String) {
        guard state == .connected else { connect(); return }
        startingActivityID = activityID
        sendNow(id: UUID().uuidString, cmd: "harmony.activityengine?runactivity",
                params: ["async": "true", "timestamp": 0, "activityId": activityID])
        // Safety net if the Hub never confirms.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000_000)
            guard let self, self.startingActivityID == activityID else { return }
            self.startingActivityID = nil
            try? await self.refreshCurrentActivity()
        }
    }

    func press(device: String, command: String) { button(device, command, "press") }
    func release(device: String, command: String) { button(device, command, "release") }

    func tap(device: String, command: String) {
        press(device: device, command: command)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)
            self?.release(device: device, command: command)
        }
    }

    private func button(_ device: String, _ command: String, _ status: String) {
        guard state == .connected else { connect(); return }
        // The doubled colons are intentional: that's the format the Hub expects.
        let action = "{\"command\":: \"\(command)\",\"type\":: \"IRCommand\",\"deviceId\":: \"\(device)\"}"
        sendNow(id: UUID().uuidString, cmd: "\(engine)?holdAction",
                params: ["status": status, "timestamp": "0", "verb": "render", "action": action])
    }

    // MARK: - Helpers

    private static func string(_ value: Any?) -> String? {
        switch value {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return nil
        }
    }
}
