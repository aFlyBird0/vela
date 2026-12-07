import Foundation
import CryptoKit
import Security

public enum CloudVault {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.aiomni.vela.signaling.v1",
         kSecAttrAccount as String: account]
    }
    public static func load<T: Decodable>(_ type: T.Type, account: String) throws -> T? {
        var q = query(account)
        q[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw RemoteError.message("Keychain unavailable.") }
        return try JSONDecoder().decode(type, from: data)
    }
    public static func save<T: Encodable>(_ item: T, account: String) throws {
        let q = query(account)
        let values: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(item),
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(q as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(q.merging(values) { _, v in v } as CFDictionary, nil) }
        guard status == errSecSuccess else { throw RemoteError.message("Keychain unavailable.") }
    }
    public static func remove(_ account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw RemoteError.message("Keychain unavailable.") }
    }
}

public struct CloudEndpoint: Codable, Sendable, Equatable {
    public let url: URL
    public let hostID: UUID
    public init(url: URL, hostID: UUID) throws {
        guard url.scheme == "https", url.host?.isEmpty == false, url.user == nil, url.password == nil,
              ["", "/"].contains(url.path), url.query == nil, url.fragment == nil else { throw RemoteError.message("Enter an HTTPS service URL.") }
        self.url = url
        self.hostID = hostID
    }
    private enum CodingKeys: String, CodingKey { case url, hostID }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(url: values.decode(URL.self, forKey: .url), hostID: values.decode(UUID.self, forKey: .hostID))
    }
    public func request(_ action: String, bearer: String, body: Data? = nil) -> URLRequest {
        let path = "v1/hosts/\(hostID.uuidString.lowercased())/\(action)"
        var request = URLRequest(url: url.appendingPathComponent(path))
        request.timeoutInterval = 25
        request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }
}

private final class CloudTrust: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public enum CloudHTTP {
    public static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: CloudTrust(), delegateQueue: nil)
    }()
    public static func data(_ request: URLRequest) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 503, request.url?.lastPathComponent == "status" {
            throw RemoteError.message("Cloud host is offline.")
        }
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw RemoteError.message("Cloud service unavailable or access denied.")
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 2000000 else { throw RemoteError.message("Cloud message too large.") }
            data.append(byte)
        }
        return data
    }
}

public struct CloudICE: Codable, Sendable {
    public let urls: [String]
    public let username: String?
    public let credential: String?
}
public struct CloudICEConfiguration: Codable, Sendable { public let iceServers: [CloudICE] }

public struct CloudPair: Codable, Sendable {
    public let name: String
    public let endpoint: CloudEndpoint
    public let bearer: String
    public let key: Data
    public let remembered: String
    public init(name: String, endpoint: CloudEndpoint, bearer: String, key: Data, remembered: String) {
        self.name = name; self.endpoint = endpoint; self.bearer = bearer; self.key = key; self.remembered = remembered
    }
}

public struct CloudCall: Codable, Sendable {
    public let path: String
    public let body: Data?
    public let token: String?
    public let remembered: String?
    public init(path: String, body: Data?, token: String?, remembered: String? = nil) {
        self.path = path; self.body = body; self.token = token; self.remembered = remembered
    }
}

public struct CloudReply: Codable, Sendable {
    public let status: Int
    public let body: Data
    public init(status: Int, body: Data) { self.status = status; self.body = body }
}

// Authenticate routing metadata and direction. The host changes epoch on each socket
// and accepts each request ID once within the timestamp window.
public struct CloudFrame: Codable, Sendable {
    public var id: String
    public var epoch: String
    public var time: Int
    public var box: Data
    public init(epoch: String) {
        id = UUID().uuidString.lowercased(); self.epoch = epoch
        time = Int(Date().timeIntervalSince1970); box = Data()
    }
    private func context(reply: Bool) -> Data {
        Data("vela.v1|\(reply ? "reply" : "call")|\(epoch)|\(id)|\(time)".utf8)
    }
    public mutating func seal<T: Encodable>(_ value: T, key: Data, reply: Bool) throws {
        let sealed = try AES.GCM.seal(JSONEncoder().encode(value), using: SymmetricKey(data: key), authenticating: context(reply: reply))
        guard let combined = sealed.combined else { throw RemoteError.message("Invalid cloud message.") }
        box = combined
    }
    public func open<T: Decodable>(_ type: T.Type, key: Data, reply: Bool) throws -> T {
        let data = try AES.GCM.open(AES.GCM.SealedBox(combined: box), using: SymmetricKey(data: key), authenticating: context(reply: reply))
        return try JSONDecoder().decode(type, from: data)
    }
}
