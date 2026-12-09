import XCTest
import RemoteCore
@testable import RemoteServer

final class RemotePrivacyIntentTests: XCTestCase {
    func testPrivacyIntentSurvivesEveryOfferStateUntilRestoreOrTokenExpiry() {
        let states = RemotePrivacyMode.allCases.flatMap { mode in
            [(mode, false, false), (mode, false, true), (mode, true, false), (mode, true, true)]
        }
        for (discoveryMode, locked, asleep) in states {
            for (offerMode, offerLocked, offerAsleep) in states {
                var intent = RemotePrivacyIntent()
                let context = "discovery=\(discoveryMode)/\(locked)/\(asleep), offer=\(offerMode)/\(offerLocked)/\(offerAsleep)"
                let initiallyPrivate = discoveryMode == .always || (discoveryMode == .lockedOrAsleep && (locked || asleep))
                XCTAssertEqual(intent.requiresIsolation(token: "first", mode: discoveryMode, locked: locked,
                                                       physicalDisplaysAsleep: asleep), initiallyPrivate, context)
                let offeredPrivate = offerMode == .always || (offerMode == .lockedOrAsleep && (offerLocked || offerAsleep))
                XCTAssertEqual(intent.requiresIsolation(token: "first", mode: offerMode, locked: offerLocked,
                                                       physicalDisplaysAsleep: offerAsleep), initiallyPrivate || offeredPrivate, context)
                XCTAssertTrue(intent.requiresIsolation(token: "second", mode: .always, locked: true, physicalDisplaysAsleep: true))
                intent.allowPhysicalDisplays(for: "first")
                XCTAssertFalse(intent.requiresIsolation(token: "first", mode: .always, locked: true, physicalDisplaysAsleep: true))
                XCTAssertTrue(intent.requiresIsolation(token: "second", mode: .off, locked: false, physicalDisplaysAsleep: false))
                intent.endConnection()
                XCTAssertTrue(intent.requiresIsolation(token: "first", mode: .always, locked: true, physicalDisplaysAsleep: true))
                intent.expire { $0 == "first" }
                XCTAssertTrue(intent.requiresIsolation(token: "first", mode: .off, locked: false, physicalDisplaysAsleep: false))
                XCTAssertFalse(intent.requiresIsolation(token: "second", mode: .off, locked: false, physicalDisplaysAsleep: false))
            }
        }
    }

    func testAutomaticModeRequiresLockOrAllPhysicalDisplaysAsleep() {
        for locked in [false, true] {
            for asleep in [false, true] {
                var intent = RemotePrivacyIntent()
                XCTAssertEqual(intent.requiresIsolation(token: "auto", mode: .lockedOrAsleep, locked: locked, physicalDisplaysAsleep: asleep), locked || asleep)
                XCTAssertFalse(intent.requiresIsolation(token: "off", mode: .off, locked: locked, physicalDisplaysAsleep: asleep))
                XCTAssertTrue(intent.requiresIsolation(token: "always", mode: .always, locked: locked, physicalDisplaysAsleep: asleep))
            }
        }
    }

    func testDiscoveringPrivateDisplayCannotFallBackOnOfferOrRetry() {
        var intent = RemotePrivacyIntent()
        XCTAssertTrue(intent.requiresIsolation(token: "controller", mode: .lockedOrAsleep, locked: false, physicalDisplaysAsleep: true))
        XCTAssertTrue(intent.requiresIsolation(token: "controller", mode: .lockedOrAsleep, locked: false, physicalDisplaysAsleep: false))
        XCTAssertTrue(intent.requiresIsolation(token: "controller", mode: .off, locked: false, physicalDisplaysAsleep: false))
        XCTAssertFalse(intent.requiresIsolation(token: "other", mode: .off, locked: false, physicalDisplaysAsleep: false))
        intent.expire { _ in false }
        XCTAssertFalse(intent.requiresIsolation(token: "controller", mode: .off, locked: false, physicalDisplaysAsleep: false))
    }

    func testRestoreOverrideAppliesOnlyToCurrentControllerUntilEnd() {
        var intent = RemotePrivacyIntent()
        XCTAssertTrue(intent.requiresIsolation(token: "controller", mode: .always, locked: true, physicalDisplaysAsleep: true))
        intent.allowPhysicalDisplays(for: "controller")
        XCTAssertFalse(intent.requiresIsolation(token: "controller", mode: .always, locked: true, physicalDisplaysAsleep: true))
        XCTAssertTrue(intent.requiresIsolation(token: "other", mode: .always, locked: true, physicalDisplaysAsleep: true))
        intent.endConnection()
        XCTAssertTrue(intent.requiresIsolation(token: "controller", mode: .always, locked: true, physicalDisplaysAsleep: true))
    }
}
