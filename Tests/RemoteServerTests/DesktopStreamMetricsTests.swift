import XCTest
import RemoteCore
import RemoteRTC
import CoreGraphics
import ImageIO

final class DesktopStreamMetricsTests: XCTestCase {
    func testMetricsUseIntervalsAndRejectResetCounters() {
        var metrics = DesktopStreamMetrics()
        func frame(_ count: Int, _ seconds: Double) -> [[String: String]] {
            [["id": "video", "type": "outbound-rtp", "kind": "video", "framesEncoded": "\(count)", "totalEncodeTime": "\(seconds)"]]
        }
        XCTAssertNil(metrics.sample(frame(100, 2)).encodeMilliseconds)
        XCTAssertEqual(metrics.sample(frame(110, 2.1)).encodeMilliseconds ?? -1, 10, accuracy: 0.001)
        XCTAssertNil(metrics.sample(frame(1, 0.02)).encodeMilliseconds)
    }
    func testOnlyTheSelectedPairSuppliesBandwidth() {
        var metrics = DesktopStreamMetrics()
        let sample = metrics.sample([
            ["id": "old", "type": "candidate-pair", "state": "succeeded", "nominated": "false", "availableOutgoingBitrate": "1"],
            ["id": "active", "type": "candidate-pair", "state": "succeeded", "nominated": "true", "availableOutgoingBitrate": "20000000", "currentRoundTripTime": "0.02"],
            ["id": "other", "type": "candidate-pair", "state": "succeeded", "nominated": "1", "bytesSent": "10"]
        ])
        XCTAssertEqual(sample.availableBitrate, 20_000_000)
        XCTAssertEqual(sample.roundTripSeconds, 0.02)
    }
    func testVideoTransportSelectsItsPairRatherThanAnUnrelatedNominatedPair() {
        var metrics = DesktopStreamMetrics()
        let sample = metrics.sample([
            ["id": "video", "type": "outbound-rtp", "kind": "video", "transportId": "transport"],
            ["id": "transport", "type": "transport", "selectedCandidatePairId": "video-pair"],
            ["id": "video-pair", "type": "candidate-pair", "state": "succeeded", "nominated": "1", "availableOutgoingBitrate": "10000000"],
            ["id": "other-pair", "type": "candidate-pair", "state": "succeeded", "nominated": "1", "availableOutgoingBitrate": "500000000"]
        ])
        XCTAssertEqual(sample.availableBitrate, 10_000_000)
    }
    @MainActor
    func testNativeLosslessReceiverRejectsOldVersionsAndClearsOnUnmatchedFrames() throws {
        let receiver = DesktopLosslessReceiver()
        var visibleCount = 0
        receiver.onChange = { tiles, _, _ in visibleCount = tiles.count }
        var marker = DesktopFrameMarker(epoch: "fixture", version: 1, width: 1280, height: 720)
        marker.rtpTimestamp = 123
        receiver.marker(marker); receiver.present(timestamp: 123, width: 1280, height: 720)
        let data = tilePNG()
        func packet(version: Int) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["type": "tile", "epoch": "fixture", "version": version,
                "width": 1280, "height": 720, "x": 0, "y": 0, "tileWidth": 2, "tileHeight": 2,
                "part": 0, "count": 1, "data": data.base64EncodedString()])
        }
        receiver.receive(try packet(version: 2)); XCTAssertEqual(visibleCount, 0)
        receiver.receive(try packet(version: 1)); XCTAssertEqual(visibleCount, 1)
        receiver.present(timestamp: 124, width: 1280, height: 720); XCTAssertEqual(visibleCount, 0)
        receiver.receive(try packet(version: 1)); XCTAssertEqual(visibleCount, 0)
        receiver.reset(); XCTAssertEqual(visibleCount, 0)
    }
    private func tilePNG() -> Data {
        let bytes = Data(repeating: 100, count: 16)
        let image = CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil); XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @MainActor
    func testMismatchedFramesDiscardCompletedAndPartialTilesAcrossSceneChanges() throws {
        let png = tilePNG()
        let split = png.count / 2
        func packet(_ scene: DesktopFrameMarker, x: Int, bytes: Data, part: Int = 0, count: Int = 1) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["type": "tile", "epoch": scene.epoch, "version": scene.version,
                "width": scene.width, "height": scene.height, "x": x, "y": 0, "tileWidth": 2, "tileHeight": 2,
                "part": part, "count": count, "data": bytes.base64EncodedString()])
        }
        var first = DesktopFrameMarker(epoch: "first", version: 1, width: 640, height: 480)
        first.rtpTimestamp = .max
        let scenes = [
            first,
            DesktopFrameMarker(epoch: "second", version: 1, width: 640, height: 480),
            DesktopFrameMarker(epoch: "first", version: 2, width: 640, height: 480),
            DesktopFrameMarker(epoch: "first", version: 1, width: 800, height: 600)
        ]
        for var next in scenes {
            next.rtpTimestamp = first.rtpTimestamp &+ 1
            for (width, height) in [(638, 480), (640, 478), (638, 478)] {
                for markerFirst in [false, true] {
                    let context = "next=\(next), mismatched=\(width)x\(height), markerFirst=\(markerFirst)"
                    let receiver = DesktopLosslessReceiver()
                    var visible: [Int] = []
                    receiver.onChange = { tiles, _, _ in visible = tiles.map(\.x).sorted() }
                    receiver.marker(first)
                    receiver.present(timestamp: first.rtpTimestamp, width: first.width, height: first.height)
                    receiver.receive(try packet(first, x: 0, bytes: png))
                    receiver.receive(try packet(first, x: 4, bytes: png.prefix(split), count: 2))
                    XCTAssertEqual(visible, [0], context)
                    receiver.present(timestamp: first.rtpTimestamp, width: width, height: height)
                    XCTAssertEqual(visible, [], context)
                    if markerFirst { receiver.marker(next) }
                    receiver.present(timestamp: next.rtpTimestamp, width: next.width, height: next.height)
                    if !markerFirst { receiver.marker(next) }
                    XCTAssertEqual(visible, [], context)
                    receiver.receive(try packet(next, x: 4, bytes: png.suffix(from: split), part: 1, count: 2))
                    XCTAssertEqual(visible, [], context)
                    receiver.receive(try packet(next, x: 4, bytes: png.prefix(split), count: 2))
                    XCTAssertEqual(visible, [4], context)
                }
            }
        }
    }

    func testInBandIdentitySurvivesEscapingAndUsesReceivedRTPClock() {
        let marker = DesktopFrameMarker(epoch: "fixture", version: 37, width: 1920, height: 1080)
        let stream = DesktopH264Identity.sei(marker) + Data([0,0,0,1,101,1,2,3])
        let decoded = DesktopH264Identity.marker(in: stream, rtpTimestamp: 0xfffffff0)
        XCTAssertEqual(decoded?.version, 37)
        XCTAssertEqual(decoded?.rtpTimestamp, 0xfffffff0)
        XCTAssertNil(DesktopH264Identity.marker(in: Data([0,0,0,1,6,5,255]), rtpTimestamp: 1))
    }
    func testHEVCRequiresHardwareRoundTripAndBothRTCAdapters() async throws {
        let result = await DesktopHEVC.capability.value
        XCTAssertEqual(result.available, result.hardwareRoundTrip && result.rtcEncoder && result.rtcDecoder && result.adapterRoundTrip)
        XCTAssertFalse(result.hardwareRoundTrip && (!result.hardwareEncoder || !result.hardwareDecoder))
        if result.hardwareRoundTrip { XCTAssertTrue(result.adapterRoundTrip, "Hardware availability must validate the actual 4K RTC adapters") }
        if let path = ProcessInfo.processInfo.environment["VELA_CODEC_PROBE_OUTPUT"] {
            try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: path))
        }
        print("HEVC synthetic probe: hardwareEncoder=\(result.hardwareEncoder), hardwareDecoder=\(result.hardwareDecoder), roundTrip=\(result.hardwareRoundTrip), rtcEncoder=\(result.rtcEncoder), rtcDecoder=\(result.rtcDecoder)")
    }
}
