import XCTest
@testable import RemoteCore

final class VirtualDisplayTests: XCTestCase {
    func testVirtualDisplayBoundsAgreeWithLogicalSizeContract() throws {
        let edges = [480, 640, 960, 1080, 1280, 1920, 2160, 3840].flatMap { edge in
            (-2...2).map { edge + $0 }
        }
        for width in edges {
            for height in edges {
                for hiDPI in [false, true] {
                    let configuration = VirtualDisplayConfiguration(width: width, height: height, hiDPI: hiDPI)
                    let physical = width >= 640 && height >= 480 && max(width, height) <= 3840 &&
                        width * height <= 8_294_400 && width.isMultiple(of: 2) && height.isMultiple(of: 2)
                    let logical = min(width, height) >= 960 && max(width, height) >= 1280
                    XCTAssertEqual((try? configuration.validate()) != nil, physical && (!hiDPI || logical),
                                   "\(width)x\(height) HiDPI=\(hiDPI)")
                }
            }
        }
    }

    func testPixelDimensionsAndHiDPIPointsAreSeparate() throws {
        let retina = VirtualDisplayConfiguration(width: 3840, height: 2160, hiDPI: true)
        try retina.validate()
        XCTAssertEqual(retina.logicalWidth, 1920); XCTAssertEqual(retina.logicalHeight, 1080)
        let portrait = VirtualDisplayConfiguration(width: 2160, height: 3840, hiDPI: true)
        try portrait.validate()
        XCTAssertEqual(portrait.logicalWidth, 1080); XCTAssertEqual(portrait.logicalHeight, 1920)
        let unscaled = VirtualDisplayConfiguration(width: 1920, height: 1080, hiDPI: false)
        try unscaled.validate(); XCTAssertEqual(unscaled.logicalWidth, 1920)
        XCTAssertEqual(try JSONDecoder().decode(VirtualDisplayConfiguration.self, from: JSONEncoder().encode(retina)), retina)
    }
    func testRejectsInvalidOrUnboundedModesBeforeCallingSystem() {
        for (width, height, hiDPI) in [(Int.max,Int.max,false),(-640,480,false),(639,480,false),
                                      (1921,1080,false),(1920,1081,false),(3840,3840,false),
                                      (7680,4320,false),(640,480,true),(1280,958,true),
                                      (958,1280,true),(960,1278,true),(720,1600,true)] {
            XCTAssertThrowsError(try VirtualDisplayConfiguration(width: width, height: height, hiDPI: hiDPI).validate())
        }
    }
    func testPhonePortraitHiDPISupportsRotatedMinimumDesktop() throws {
        for (width, height) in [(960,1280),(960,1920),(1080,1920),(1080,2160),
                                (1080,2340),(1080,2400),(1170,2532),(1284,2778)] {
            let configuration = VirtualDisplayConfiguration(width: width, height: height, hiDPI: true)
            try configuration.validate()
            XCTAssertEqual(configuration.logicalWidth, width / 2)
            XCTAssertEqual(configuration.logicalHeight, height / 2)
        }
        try VirtualDisplayConfiguration(width: 720, height: 1600, hiDPI: false).validate()
    }
}
