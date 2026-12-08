import Foundation
import WebRTC

/// H.264 user_data_unregistered SEI survives the sender's randomized RTP offset.
/// Receivers associate the identity with the timestamp of the received access unit.
public enum DesktopH264Identity {
    public static let uuid: [UInt8] = [86,101,108,97,70,114,97,109,101,73,68,45,118,49,0,1]
    public static func sei(_ marker: DesktopFrameMarker) -> Data {
        guard let json = try? JSONEncoder().encode(marker), json.count <= 512 else { return Data() }
        let payload = uuid + json
        var rbsp: [UInt8] = [5]
        var size = payload.count
        while size >= 255 { rbsp.append(255); size -= 255 }
        rbsp.append(UInt8(size)); rbsp += payload; rbsp.append(128)
        var escaped: [UInt8] = [0,0,0,1,6], zeros = 0
        for byte in rbsp {
            if zeros >= 2 && byte <= 3 { escaped.append(3); zeros = 0 }
            escaped.append(byte); zeros = byte == 0 ? zeros + 1 : 0
        }
        return Data(escaped)
    }
    public static func marker(in data: Data, rtpTimestamp: UInt32) -> DesktopFrameMarker? {
        let limit = min(data.count, 65536)
        guard limit >= 5 else { return nil }
        return data.withUnsafeBytes { raw -> DesktopFrameMarker? in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return nil }
            // Find first Annex-B start code.
            func nextStartCode(from start: Int) -> (pos: Int, nalStart: Int)? {
                var p = start
                while p + 3 < limit {
                    if base[p] == 0 && base[p + 1] == 0 {
                        if base[p + 2] == 1 { return (p, p + 3) }
                        if base[p + 2] == 0 && base[p + 3] == 1 { return (p, p + 4) }
                    }
                    p += 1
                }
                return nil
            }
            guard var current = nextStartCode(from: 0) else { return nil }
            var rbsp: [UInt8] = []
            while current.nalStart < limit {
                let next = nextStartCode(from: current.nalStart)
                let end = next?.pos ?? limit
                let nalType = base[current.nalStart] & 31
                if nalType == 6 {
                    rbsp.removeAll(keepingCapacity: true)
                    rbsp.reserveCapacity(end - current.nalStart)
                    var zeros = 0
                    var j = current.nalStart + 1
                    while j < end {
                        let byte = base[j]
                        j += 1
                        if zeros >= 2 && byte == 3 { zeros = 0; continue }
                        rbsp.append(byte)
                        zeros = byte == 0 ? zeros + 1 : 0
                    }
                    var cursor = 0
                    while cursor + 2 <= rbsp.count {
                        var type = 0, size = 0
                        while cursor < rbsp.count && rbsp[cursor] == 255 { type += 255; cursor += 1 }
                        guard cursor < rbsp.count else { break }; type += Int(rbsp[cursor]); cursor += 1
                        while cursor < rbsp.count && rbsp[cursor] == 255 { size += 255; cursor += 1 }
                        guard cursor < rbsp.count else { break }; size += Int(rbsp[cursor]); cursor += 1
                        guard size <= rbsp.count - cursor else { break }
                        if type == 5, size > 16, size <= 528 {
                            var matches = true
                            for k in 0..<16 where rbsp[cursor + k] != uuid[k] { matches = false; break }
                            if matches,
                               var marker = try? JSONDecoder().decode(DesktopFrameMarker.self, from: Data(rbsp[(cursor + 16)..<(cursor + size)])) {
                                marker.rtpTimestamp = rtpTimestamp
                                return marker
                            }
                        }
                        cursor += size
                    }
                } else if nalType >= 1 && nalType <= 5 {
                    // Vela prepends SEI before VCL slices; stop scanning once video slice data begins.
                    break
                }
                guard let next else { break }
                current = next
            }
            return nil
        }
    }
}

final class DesktopTrackedDecoder: NSObject, RTCVideoDecoder {
    let decoder: RTCVideoDecoder
    let identity: DesktopFrameIdentity
    init(_ decoder: RTCVideoDecoder, identity: DesktopFrameIdentity) { self.decoder = decoder; self.identity = identity }
    func setCallback(_ callback: @escaping RTCVideoDecoderCallback) { decoder.setCallback(callback) }
    func startDecode(withNumberOfCores cores: Int32) -> Int { decoder.startDecode(withNumberOfCores: cores) }
    func release() -> Int { decoder.release() }
    func decode(_ image: RTCEncodedImage, missingFrames: Bool, codecSpecificInfo info: RTCCodecSpecificInfo?, renderTimeMs: Int64) -> Int {
        identity.received(image.buffer, timestamp: image.timeStamp)
        return decoder.decode(image, missingFrames: missingFrames, codecSpecificInfo: info, renderTimeMs: renderTimeMs)
    }
    func implementationName() -> String { decoder.implementationName() }
}
