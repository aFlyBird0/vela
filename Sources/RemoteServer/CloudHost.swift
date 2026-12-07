import Foundation
import RemoteCore

@MainActor
final class CloudHost {
    struct Registration: Codable {
        let endpoint: CloudEndpoint
        let token: String
        var viewer: String { RemoteSecurity.hash(Data(("viewer:" + token).utf8)) }
        var pair: CloudPair?
    }
    let account: String
    private var loop: Task<Void, Never>?
    private var socket: URLSessionWebSocketTask?
    private var generation = UUID()
    private(set) var registration: Registration?
    private(set) var online = false
    var handle: ((CloudCall) async -> CloudReply)?
    init(files: RemoteFiles) { account = "host." + RemoteSecurity.hash(Data(files.directory.path.utf8)) }
    var enabled: Bool { UserDefaults.standard.bool(forKey: account) }

    func enroll(url: URL, code: String) async throws {
        let parts = code.split(separator: ".")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])), parts[1].count == 64 else {
            throw RemoteError.message("Invalid host enrollment code.")
        }
        let endpoint = try CloudEndpoint(url: url, hostID: id)
        let pending = try CloudVault.load(Registration.self, account: account + ".pending")
        let value: Registration
        if let pending, pending.endpoint == endpoint { value = pending }
        else { value = Registration(endpoint: endpoint, token: try RemoteSecurity.hash(RemoteSecurity.randomBytes(count: 32))) }
        try CloudVault.save(value, account: account + ".pending")
        let hashes = ["host": RemoteSecurity.hash(Data(value.token.utf8)), "viewer": RemoteSecurity.hash(Data(value.viewer.utf8))]
        _ = try await CloudHTTP.data(endpoint.request("register", bearer: String(parts[1]), body: JSONEncoder().encode(hashes)))
        try CloudVault.save(value, account: account)
        UserDefaults.standard.set(true, forKey: account)
        try? CloudVault.remove(account + ".pending")
    }
    func disable() throws {
        UserDefaults.standard.removeObject(forKey: account)
        stop()
        try CloudVault.remove(account)
        try CloudVault.remove(account + ".pending")
    }
    func forgetPair() throws {
        guard enabled, var value = try CloudVault.load(Registration.self, account: account), value.pair != nil else { return }
        value.pair = nil
        try CloudVault.save(value, account: account)
        stop()
        start()
    }
    func pair(remembered: String) throws -> CloudPair {
        guard var current = registration, online else { throw RemoteError.message("Cloud host is offline.") }
        let pair = CloudPair(name: Host.current().localizedName ?? "Mac", endpoint: current.endpoint,
                             bearer: try RemoteSecurity.hash(RemoteSecurity.randomBytes(count: 32)), key: try RemoteSecurity.randomBytes(count: 32), remembered: remembered)
        current.pair = pair
        try CloudVault.save(current, account: account)
        stop()
        start()
        return pair
    }
    func credentials() async throws -> CloudICEConfiguration {
        guard let current = registration else { throw RemoteError.message("Cloud host is offline.") }
        let request = current.endpoint.request("ice", bearer: current.token, body: Data())
        return try JSONDecoder().decode(CloudICEConfiguration.self, from: await CloudHTTP.data(request))
    }
    func start() {
        guard enabled, loop == nil else { return }
        let run = UUID()
        generation = run
        loop = Task { [weak self] in
            guard let self else { return }
            var delay = 1
            while !Task.isCancelled && generation == run {
                do {
                    guard let current = try CloudVault.load(Registration.self, account: account) else { break }
                    registration = current
                    let epoch = UUID().uuidString.lowercased()
                    var request = current.endpoint.request("socket", bearer: current.token)
                    var url = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
                    url.scheme = "wss"; request.url = url.url
                    request.setValue(epoch, forHTTPHeaderField: "X-Vela-Epoch")
                    request.setValue(RemoteSecurity.hash(Data((current.pair?.bearer ?? current.viewer).utf8)),
                                     forHTTPHeaderField: "X-Vela-Viewer")
                    let ws = CloudHTTP.session.webSocketTask(with: request)
                    socket = ws; ws.maximumMessageSize = 300000; ws.resume()
                    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                        ws.sendPing { error in
                            if let error { continuation.resume(throwing: error) }
                            else { continuation.resume() }
                        }
                    }
                    guard generation == run else { return }
                    online = true; delay = 1
                    let clock = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
                    var used = [String: TimeInterval]()
                    while !Task.isCancelled {
                        let message = try await ws.receive()
                        guard generation == run else { return }
                        guard case let .string(string) = message, let pair = registration?.pair,
                              var frame = try? JSONDecoder().decode(CloudFrame.self, from: Data(string.utf8)),
                              UUID(uuidString: frame.id) != nil, frame.epoch == epoch,
                              abs(Double(frame.time) - (clock + ProcessInfo.processInfo.systemUptime)) <= 90,
                              let call = try? frame.open(CloudCall.self, key: pair.key, reply: false) else { continue }
                        let now = ProcessInfo.processInfo.systemUptime
                        used = used.filter { now - $0.value < 190 }
                        guard used.count < 4096, used.updateValue(now, forKey: frame.id) == nil,
                              let handle else { continue }
                        let reply = await handle(call)
                        guard generation == run, registration?.pair?.key == pair.key else { continue }
                        try frame.seal(reply, key: pair.key, reply: true)
                        try await ws.send(.string(String(decoding: JSONEncoder().encode(frame), as: UTF8.self)))
                    }
                } catch { /* Re-register after sleep, network changes, or a service restart. */ }
                guard generation == run else { return }
                online = false; socket?.cancel(); socket = nil
                try? await Task.sleep(for: .seconds(delay))
                delay = min(delay * 2, 30)
            }
        }
    }
    func stop() {
        generation = UUID()
        loop?.cancel(); loop = nil; socket?.cancel(); socket = nil; online = false; registration = nil
    }
}
