import XCTest
@testable import RemoteCore

final class CloudSignalingTests: XCTestCase {
    func testBrowserAndCloudDeviceGrantsRemainIndependent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = RemoteFiles(directory: directory)
        let browser = RememberedBrowsers(files: files)
        let cloud = RememberedBrowsers(files: files, scope: .cloud)
        let browserToken = try browser.issue(binding: "host", replacing: nil)
        let cloudToken = try cloud.issue(binding: "host.cloud.v1", replacing: nil)
        XCTAssertTrue(try browser.validate(browserToken, binding: "host"))
        XCTAssertFalse(try browser.validate(cloudToken, binding: "host.cloud.v1"))
        XCTAssertTrue(try cloud.validate(cloudToken, binding: "host.cloud.v1"))
    }
    func testOnlyHTTPSOriginsAreAccepted() throws {
        for value in ["http://example.org", "https://user@example.org", "https://example.org/api", "https://example.org?q=1"] {
            XCTAssertThrowsError(try CloudEndpoint(url: XCTUnwrap(URL(string: value)), hostID: UUID()))
        }
        let id = UUID()
        let endpoint = try CloudEndpoint(url: XCTUnwrap(URL(string: "https://example.org/")), hostID: id)
        let request = endpoint.request("status", bearer: "test")
        XCTAssertEqual(request.url?.path, "/v1/hosts/" + id.uuidString.lowercased() + "/status")
        XCTAssertNil(request.url?.query)
    }
    func testFrameAuthenticatesDirectionIdentityEpochAndTime() throws {
        let key = try RemoteSecurity.randomBytes(count: 32)
        let call = CloudCall(path: "poll", body: nil, token: "synthetic", remembered: nil)
        var frame = CloudFrame(epoch: UUID().uuidString.lowercased())
        try frame.seal(call, key: key, reply: false)
        XCTAssertEqual(try frame.open(CloudCall.self, key: key, reply: false).path, "poll")
        XCTAssertThrowsError(try frame.open(CloudCall.self, key: key, reply: true))
        XCTAssertThrowsError(try frame.open(CloudCall.self, key: RemoteSecurity.randomBytes(count: 32), reply: false))
        for field in [\CloudFrame.id, \CloudFrame.epoch] {
            var modified = frame
            modified[keyPath: field] = UUID().uuidString.lowercased()
            XCTAssertThrowsError(try modified.open(CloudCall.self, key: key, reply: false))
        }
        frame.time += 1
        XCTAssertThrowsError(try frame.open(CloudCall.self, key: key, reply: false))
    }
}
