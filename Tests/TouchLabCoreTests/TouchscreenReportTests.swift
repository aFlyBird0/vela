import CoreGraphics
import Foundation
import Testing
@testable import TouchLabCore

@Test func quantizedContactsKeepTheirIdentityAcrossLiftsAndSlotOrder() throws {
    for id: UInt8 in [0, 1, 127, 254, 255] {
        for tick in 0...32 {
            let x = Double(tick) / 32
            let y = 1 - x
            let contact = TouchscreenReport.Contact(id: id, x: x, y: y)
            let other = TouchscreenReport.Contact(id: id &+ 1, x: y, y: x)
            for first in [true, false] {
                let down = Array(try TouchscreenReport.encode(first ? [contact, other] : [other, contact]))
                let up = Array(try TouchscreenReport.encode(first ? [contact.released, other] : [other, contact.released]))
                let slot = first ? 1 : 7
                #expect(up[slot] == 4 && down[slot] == 7)
                #expect(down[slot + 1] == id)
                #expect(down.last == 2 && up.last == 2)
                #expect(down.enumerated().allSatisfy { index, value in index == slot || value == up[index] })
                let reportX = Int(up[slot + 2]) | Int(up[slot + 3]) << 8
                let reportY = Int(up[slot + 4]) | Int(up[slot + 5]) << 8
                #expect(abs(Double(reportX) - x * 32767) <= 0.5)
                #expect(abs(Double(reportY) - y * 32767) <= 0.5)
            }
        }
    }
}

@Test func parallelReportLayout() throws {
    let contacts = [TouchscreenReport.Contact(id: 7, x: 0, y: 1), .init(id: 9, x: 1, y: 0.5)]
    let bytes = Array(try TouchscreenReport.encode(contacts))
    #expect(bytes == [1, 7, 7, 0, 0, 255, 127, 7, 9, 255, 127, 0, 64, 2])
    #expect(bytes.count == TouchscreenReport.inputSize)
}

@Test func releasePreservesIdentityAndPosition() throws {
    let contact = TouchscreenReport.Contact(id: 11, x: 0.25, y: 0.75)
    let down = Array(try TouchscreenReport.encode([contact]))
    let up = Array(try TouchscreenReport.encode([contact.released]))
    #expect(down[1] == 7 && up[1] == 4)
    #expect(Array(down[2...6]) == Array(up[2...6]))
    #expect(down.last == 1 && up.last == 1)
    #expect(Array(try TouchscreenReport.encode([])) == [1] + Array(repeating: 0, count: 13))
}

@Test func rejectMalformedFrames() {
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode([.init(id: 1, x: .nan, y: 0)])
    }
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode([.init(id: 1, x: 0, y: .infinity)])
    }
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode([.init(id: 1, x: -0.01, y: 0)])
    }
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode([.init(id: 1, x: 0, y: 1.01)])
    }
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode([.init(id: 1, x: 0, y: 0), .init(id: 1, x: 1, y: 1)])
    }
    #expect(throws: TouchscreenReport.ValidationError.self) {
        try TouchscreenReport.encode((1...3).map { .init(id: UInt8($0), x: 0, y: 0) })
    }
}

@Test func mixedLiftCountsAllValidContacts() throws {
    let first = TouchscreenReport.Contact(id: 1, x: 0.2, y: 0.3)
    let second = TouchscreenReport.Contact(id: 2, x: 0.8, y: 0.7)
    let mixed = Array(try TouchscreenReport.encode([first.released, second]))
    #expect(mixed[1] == 4 && mixed[7] == 7 && mixed.last == 2)
    let lifted = Array(try TouchscreenReport.encode([first.released, second.released]))
    #expect(lifted[1] == 4 && lifted[7] == 4 && lifted.last == 2)
}

@Test func featureResponseIncludesReportIDAndRejectsInvalidRequests() throws {
    #expect(try TouchscreenReport.featureResponse(reportID: 2, maximumSize: 2) == Data([2, 2]))
    #expect(try TouchscreenReport.featureResponse(reportID: 2, maximumSize: 64) == Data([2, 2]))
    for id: UInt8? in [nil, 0, 1, 3] {
        #expect(throws: TouchscreenReport.ValidationError.self) {
            try TouchscreenReport.featureResponse(reportID: id, maximumSize: 2)
        }
    }
    for size in [-1, 0, 1] {
        #expect(throws: TouchscreenReport.ValidationError.self) {
            try TouchscreenReport.featureResponse(reportID: 2, maximumSize: size)
        }
    }
}

/// Independent HID short-item walk catches encoder/descriptor length drift.
@Test func descriptorHasTwoFingerCollectionsAndCorrectBitCounts() throws {
    let bytes = Array(TouchscreenReport.descriptor)
    var index = 0, page = 0, size = 0, count = 0, reportID = 0, depth = 0, fingers = 0
    var bits: [Int: Int] = [:], features: [Int: Int] = [:]
    var stack: [(Int, Int, Int, Int)] = []
    while index < bytes.count {
        let prefix = bytes[index]; index += 1
        #expect(prefix != 0xfe)
        let length = [0, 1, 2, 4][Int(prefix & 3)]
        #expect(index + length <= bytes.count)
        var value = 0
        for offset in 0..<length { value |= Int(bytes[index + offset]) << (8 * offset) }
        index += length
        switch prefix & 0xfc {
        case 0x04: page = value
        case 0x74: size = value
        case 0x94: count = value
        case 0x84: reportID = value
        case 0xa4: stack.append((page, size, count, reportID))
        case 0xb4: (page, size, count, reportID) = stack.removeLast()
        case 0x08: if page == 0x0d && value == 0x22 { fingers += 1 }
        case 0xa0: depth += 1
        case 0xc0: depth -= 1; #expect(depth >= 0)
        case 0x80: bits[reportID, default: 0] += size * count
        case 0xb0: features[reportID, default: 0] += size * count
        default: break
        }
    }
    #expect(depth == 0 && stack.isEmpty && fingers == 2)
    #expect(bits == [1: 104])
    #expect(features == [2: 8])
}

@Test func teardownOnlySubmitsReportsForAnActiveDeviceThatAttemptedInput() throws {
    let down = TouchscreenReport.Contact(id: 255, x: 0.25, y: 0.75)
    let other = TouchscreenReport.Contact(id: 0, x: 1, y: 0)
    for contacts in [[], [down], [down.released], [down, other], [other, down.released]] {
        for activated in [false, true] {
            for attempted in [false, true] {
                let reports = TouchscreenReport.teardownReports(activated: activated, attemptedInput: attempted, contacts: contacts)
                if activated && attempted {
                    #expect(reports.count == 2)
                    #expect(reports.first == contacts.map(\.released))
                    #expect(reports.last == [])
                } else {
                    #expect(reports.isEmpty)
                }
            }
        }
    }
}

@Test func touchReceiverAndReportCoordinatesFollowTheSelectedDisplay() {
    for x: CGFloat in [-5120, 0, 2560] {
        for y: CGFloat in [-1600, 0, 900] {
            for size in [CGSize(width: 2056, height: 1329), CGSize(width: 1080, height: 1920)] {
                let screen = CGRect(origin: CGPoint(x: x, y: y), size: size)
                for top: CGFloat in [0, 24, 40] {
                    let visible = CGRect(x: x + 60, y: y, width: size.width - 60, height: size.height - top)
                    let local = TouchDisplayGeometry.receiverFrame(on: screen, visible: visible)
                    let global = local.offsetBy(dx: x, dy: y)
                    #expect(global.midX == visible.midX && global.midY == visible.midY)
                    #expect(visible.contains(global))
                    for u: CGFloat in [0, 0.25, 1] {
                        for v: CGFloat in [0, 0.75, 1] {
                            let point = CGPoint(x: x + u * size.width, y: y + v * size.height)
                            #expect(TouchDisplayGeometry.normalized(point, on: screen) == CGPoint(x: u, y: 1 - v))
                        }
                    }
                }
            }
        }
    }
}
