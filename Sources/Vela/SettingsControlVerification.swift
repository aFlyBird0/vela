import AppKit
import VelaLocalization

@MainActor
private final class SwitchActionProbe: NSObject {
    var actions = 0
    @objc func changed(_ sender: NSSwitch) { actions += 1 }
    @objc func clicked(_ sender: NSButton) { actions += 1 }
}

/// Isolated UI checks: no visible windows, hotkeys, power assertions, or remote services.
@MainActor
func verifySettingsControls() {
    let toggle = SettingsStyle.compactSwitch()
    let regular = NSSwitch()
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView!.addSubview(toggle)
    window.contentView!.addSubview(regular)
    window.contentView!.layoutSubtreeIfNeeded()
    let size = toggle.intrinsicContentSize
    precondition(toggle.controlSize == .mini)
    precondition(size.width < regular.intrinsicContentSize.width && size.height < regular.intrinsicContentSize.height)
    let probe = SwitchActionProbe()
    toggle.target = probe; toggle.action = #selector(SwitchActionProbe.changed(_:))
    toggle.performClick(nil)
    precondition(toggle.state == .on && probe.actions == 1)
    toggle.performClick(nil)
    precondition(toggle.state == .off && probe.actions == 2)
    print("PASS: native compact switches use \(Int(size.width))x\(Int(size.height)) pt and preserve state/action behavior")
    let scrollReview = VelaScrollView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
    scrollReview.hasVerticalScroller = true
    scrollReview.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 1000))
    scrollReview.scrollerStyle = .legacy
    precondition(scrollReview.scrollerStyle == .overlay)
    scrollReview.layoutSubtreeIfNeeded()
    let scroller = scrollReview.verticalScroller!
    scroller.frame = NSRect(x: 0, y: 0, width: 14, height: 200)
    scroller.isEnabled = true; scroller.knobProportion = 0.25; scroller.doubleValue = 0.4
    scroller.checkSpaceForParts()
    let viewport = scrollReview.contentView.bounds.size
    let enter = NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    let leave = NSEvent.enterExitEvent(with: .mouseExited, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    func thumbMetrics() -> (width: Int, alpha: CGFloat) {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 28, pixelsHigh: 400,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        context.cgContext.clear(CGRect(x: 0, y: 0, width: 28, height: 400))
        context.cgContext.scaleBy(x: 2, y: 2)
        scroller.effectiveAppearance.performAsCurrentDrawingAppearance { scroller.drawKnob() }
        context.flushGraphics(); NSGraphicsContext.restoreGraphicsState()
        var columns = Set<Int>(), alpha: CGFloat = 0
        for y in 0..<400 { for x in 0..<28 {
            let value = bitmap.colorAt(x: x, y: y)!.alphaComponent
            if value > 0.05 { columns.insert(x) }
            alpha = max(alpha, value)
        }}
        return (columns.count, alpha)
    }
    for appearance: NSAppearance.Name in [.aqua, .darkAqua] {
        scroller.appearance = NSAppearance(named: appearance)
        scroller.mouseExited(with: leave)
        let rest = thumbMetrics()
        scroller.mouseEntered(with: enter)
        let hover = thumbMetrics()
        precondition(rest.width > 0 && hover.width > rest.width)
        precondition(hover.alpha >= rest.alpha)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            precondition(rest.alpha < 1 && hover.alpha > rest.alpha + 0.1)
        }
        precondition(scrollReview.contentView.bounds.size == viewport && scroller.doubleValue == 0.4)
    }
    print("PASS: thin translucent overlay thumbs expand and strengthen on hover without changing scroll values or viewport")

    let suite = "Vela.controls.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    let pet = try! PetController(defaults: defaults)
    defer { pet.hide(); defaults.removePersistentDomain(forName: suite) }
    pet.resize(to: 24)
    pet.container.setControlsVisible(true)
    precondition(pet.blackoutButton.image != nil && !pet.blackoutButton.helpText.isEmpty)
    precondition(pet.modeButton.frame.maxX < pet.blackoutButton.frame.minX &&
                 pet.blackoutButton.frame.maxX < pet.settingsButton.frame.minX &&
                 pet.controls.frame.maxX <= pet.container.bounds.maxX)
    var requested = false
    pet.onBlackout = { requested = true }
    pet.blackoutButton.performClick(nil)
    precondition(requested && !pet.container.controlsVisible)
    pet.setBlackout(active: false, starting: true)
    precondition(!pet.blackoutButton.isEnabled)
    pet.setBlackout(active: true)
    precondition(!pet.blackoutButton.isEnabled)
    pet.setBlackout(active: false)
    precondition(pet.blackoutButton.isEnabled)
    print("PASS: companion blackout action, help, layout, and busy/active states")

    pet.showIfPreferred()
    precondition(pet.panel.isVisible)
    pet.setVisibilityPreference(false)
    precondition(!pet.panel.isVisible)
    let reopened = try! PetController(defaults: UserDefaults(suiteName: suite)!)
    defer { reopened.hide() }
    reopened.showIfPreferred()
    precondition(!reopened.panel.isVisible)
    reopened.setVisibilityPreference(true)
    precondition(reopened.panel.isVisible)
    reopened.hide() // Application termination hides the panel without changing the preference.
    pet.showIfPreferred()
    precondition(pet.panel.isVisible)
    pet.setVisibilityPreference(false)
    pet.resetPreferences()
    reopened.showIfPreferred()
    precondition(reopened.panel.isVisible)
    reopened.hide()
    print("PASS: companion visibility is restored from preferences and reset to visible")

    for (elapsed, expected) in [(0.0, 5), (0.999, 5), (1.0, 4), (2.0, 3), (3.0, 2), (4.0, 1), (4.999, 1)] {
        precondition(BlackoutCountdownFrame(elapsed: elapsed).number == expected)
    }
    precondition(BlackoutCountdownFrame(elapsed: 5).number == nil)
    let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState), virtualKey: 53, keyDown: true)!
    event.setIntegerValueField(.eventSourceUnixProcessID, value: 0)
    precondition(BlackoutCountdown.isCancelInput(event))
    event.setIntegerValueField(.keyboardEventKeycode, value: 0)
    precondition(!BlackoutCountdown.isCancelInput(event))
    event.setIntegerValueField(.keyboardEventKeycode, value: 53)
    event.setIntegerValueField(.eventSourceUnixProcessID, value: 123)
    precondition(!BlackoutCountdown.isCancelInput(event))
    let countdown = BlackoutCountdownView(frame: NSRect(x: 0, y: 0, width: 960, height: 640))
    countdown.elapsed = 2.3
    let image = countdown.bitmapImageRepForCachingDisplay(in: countdown.bounds)!
    countdown.cacheDisplay(in: countdown.bounds, to: image)
    precondition(!countdown.isOpaque &&
                 abs(image.colorAt(x: 0, y: 0)!.alphaComponent - BlackoutCountdownFrame(elapsed: 2.3).backgroundOpacity) < 0.02)
    if let path = ProcessInfo.processInfo.environment["VELA_COUNTDOWN_PREVIEW"] {
        try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
    for (elapsed, opacity) in [(0.0, 0.0), (2.5, 0.5), (5.0, 1.0), (6.0, 1.0)] {
        countdown.elapsed = elapsed
        countdown.cacheDisplay(in: countdown.bounds, to: image)
        precondition(abs(image.colorAt(x: 0, y: 0)!.alphaComponent - opacity) < 0.02)
        if elapsed >= 5 {
            let center = image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)!
            precondition(center.redComponent < 0.01 && center.greenComponent < 0.01 && center.blueComponent < 0.01)
            precondition(center.alphaComponent > 0.99)
        }
    }
    print("PASS: five-second countdown, physical Escape cancellation, and transparent-to-black background")
    let originalDisplays = [
        NSRect(x: -2560, y: 0, width: 2560, height: 1440),
        NSRect(x: 0, y: 0, width: 2056, height: 1329),
        NSRect(x: 6672, y: 0, width: 1920, height: 1080)
    ]
    let beforeMirror = BlackoutCountdown.transitionCoverFrame(originalDisplays)
    let mirroredSource = NSRect(x: 4616, y: 0, width: 1920, height: 1080)
    precondition(beforeMirror.contains(mirroredSource))
    let physical = BlackoutCountdown.transitionCoverFrame(Array(originalDisplays.prefix(2)))
    let beforeInsertion = BlackoutCountdown.displayInsertionCoverFrame(
        desktop: beforeMirror, physical: physical,
        displaySize: NSSize(width: 1920, height: 1080), primaryTop: 1329)
    precondition(beforeInsertion.contains(originalDisplays[0].offsetBy(dx: -1920, dy: 0)))
    precondition(beforeInsertion.contains(beforeMirror) && beforeInsertion.maxX == beforeMirror.maxX)
    let afterDisconnect = BlackoutCountdown.transitionCoverFrame(
        [NSRect(x: 2056, y: -260, width: 1920, height: 1080)], retaining: beforeMirror)
    precondition(afterDisconnect.contains(beforeMirror) && afterDisconnect.minY == -260)
    print("PASS: the blackout transition cover spans virtual-display insertion and mirroring")

    let privacyPanel = BlackoutPrivacyScreen.Panel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                                                   styleMask: [.borderless], backing: .buffered, defer: false)
    privacyPanel.isReleasedWhenClosed = false
    defer { privacyPanel.close() }
    let unlock = NSButton(title: "Unlock", target: probe, action: #selector(SwitchActionProbe.clicked(_:)))
    privacyPanel.contentView?.addSubview(unlock)
    privacyPanel.unlockButton = unlock
    let returnKey = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: privacyPanel.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
        isARepeat: false, keyCode: 36)!
    let actionsBeforePrivacy = probe.actions
    privacyPanel.setUnlockReady(false)
    precondition(!privacyPanel.performKeyEquivalent(with: returnKey) && probe.actions == actionsBeforePrivacy)
    privacyPanel.setUnlockReady(true)
    precondition(privacyPanel.defaultButtonCell === unlock.cell && privacyPanel.firstResponder === unlock)
    precondition(privacyPanel.performKeyEquivalent(with: returnKey) && probe.actions == actionsBeforePrivacy + 1)
    privacyPanel.setUnlockReady(false)
    precondition(!privacyPanel.performKeyEquivalent(with: returnKey) && probe.actions == actionsBeforePrivacy + 1)
    print("PASS: Return activates the focused privacy-screen default button only while it is ready")
}
