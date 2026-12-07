import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import RemoteCore
import VelaLocalization

@MainActor
final class BlackoutPrivacyScreen: NSObject {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }

    private var panels: [UInt32: Panel] = [:]
    private var buttons: [NSButton] = []
    private var messages: [NSTextField] = []
    private var screenObserver: NSObjectProtocol?
    private var right: LARight?
    private var closed = false
    private let restore: (Bool) async -> Bool

    init(restore: @escaping (Bool) async -> Bool) {
        self.restore = restore
    }

    static var canAuthenticate: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func show(reconnect: () throws -> Set<UInt32>, displaysReady: () -> Bool) async {
        var token = CGDisplayFadeReservationToken()
        let reserved = CGAcquireDisplayFadeReservation(10, &token) == .success
        defer { if reserved { _ = CGReleaseDisplayFadeReservation(token) } }
        do {
            guard reserved, CGDisplayFade(token, 0, Float(kCGDisplayBlendNormal), Float(kCGDisplayBlendSolidColor),
                                          0, 0, 0, 1) == .success else {
                throw RemoteError.message("The physical display privacy screen could not be opened.")
            }
            let ids = try reconnect()
            for _ in 0..<25 {
                guard !closed else { return }
                let screens = Self.currentScreens()
                if displaysReady(), ids.allSatisfy({ screens[$0] != nil }),
                   let focusID = ids.sorted().first(where: { CGDisplayIsBuiltin($0) != 0 }) ?? ids.min() {
                    for id in ids.sorted() {
                        guard let screen = screens[id] else { continue }
                        let panel = makePanel(screen: screen)
                        panels[id] = panel
                        panel.orderFrontRegardless()
                        panel.displayIfNeeded()
                    }
                    NSApp.activate()
                    panels[focusID]?.makeKeyAndOrderFront(nil)
                    let bounds = CGDisplayBounds(focusID)
                    CGWarpMouseCursorPosition(CGPoint(x: bounds.midX, y: bounds.midY))
                    screenObserver = NotificationCenter.default.addObserver(
                        forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
                    ) { [weak self] _ in
                        MainActor.assumeIsolated { self?.screenParametersChanged() }
                    }
                    return
                }
                try await Task.sleep(for: .milliseconds(40))
            }
            throw RemoteError.message("The physical display privacy screen could not be opened.")
        } catch {
            guard !closed else { return }
            _ = await restore(false)
        }
    }

    private static func currentScreens() -> [UInt32: NSScreen] {
        var screens: [UInt32: NSScreen] = [:]
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                screens[id.uint32Value] = screen
            }
        }
        return screens
    }

    private func makePanel(screen: NSScreen) -> Panel {
        let panel = Panel(contentRect: NSRect(origin: .zero, size: screen.frame.size), styleMask: [.borderless],
                          backing: .buffered, defer: false, screen: screen)
        panel.setFrame(screen.frame, display: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.isOpaque = true
        panel.backgroundColor = .black
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.title = L("Vela Privacy Screen")
        let content = NSView()
        panel.contentView = content
        let icon = NSImageView(image: NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 48, weight: .light)
        icon.contentTintColor = .secondaryLabelColor
        let heading = NSTextField(labelWithString: L("Vela Privacy Screen"))
        heading.font = .systemFont(ofSize: 30, weight: .semibold)
        let hint = NSTextField(labelWithString: L("Use Touch ID or your Mac password to restore these displays."))
        hint.textColor = .secondaryLabelColor
        let button = NSButton(title: L("Unlock Physical Displays…"), target: self, action: #selector(unlock(_:)))
        button.bezelStyle = .rounded
        button.controlSize = .large
        button.keyEquivalent = "\r"
        let message = NSTextField(labelWithString: "")
        message.textColor = .secondaryLabelColor
        buttons.append(button)
        messages.append(message)
        let stack = NSStackView(views: [icon, heading, hint, button, message])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])
        return panel
    }

    @objc private func unlock(_ sender: NSButton) {
        guard right == nil, let panel = sender.window as? Panel else { return }
        let authorization = LARight()
        right = authorization
        buttons.forEach { $0.isEnabled = false }
        messages.forEach { $0.stringValue = "" }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        Task { [weak self, weak panel] in
            guard let self, let panel, !closed else { return }
            do {
                try await authorization.authorize(localizedReason: L("Unlock this Mac’s physical displays."), in: panel)
                guard !closed, right === authorization else { return }
                if authorization.state == .authorized, await restore(true) { return }
            } catch {
                // Cancellation and authentication failures leave the privacy screen up.
            }
            guard !closed, right === authorization else { return }
            right = nil
            messages.forEach { $0.stringValue = L("Displays are still protected. Try again.") }
            buttons.forEach { $0.isEnabled = true }
        }
    }

    private func screenParametersChanged() {
        let screens = Self.currentScreens()
        for (id, panel) in panels {
            if let screen = screens[id] { panel.setFrame(screen.frame, display: true) }
        }
    }

    func close() {
        closed = true
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        for panel in panels.values { panel.close() }
        panels.removeAll()
        buttons.removeAll()
        messages.removeAll()
        right = nil
    }
}
