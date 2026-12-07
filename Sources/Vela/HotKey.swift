import VelaLocalization
import AppKit
import Carbon

enum ShortcutAction: String, CaseIterable {
    case toggleKeepAwake
    case keepDisplayAwake
    case keepSystemAwake
    case keepLidAwake
    case toggleAgentWatch
    case disconnectDisplays

    var eventID: UInt32 { UInt32(Self.allCases.firstIndex(of: self)! + 1) }

    var title: String {
        switch self {
        case .toggleKeepAwake: L("Toggle keep-awake")
        case .keepDisplayAwake: L("Keep display awake")
        case .keepSystemAwake: L("Allow display sleep, keep system running")
        case .keepLidAwake: L("Start closed-lid keep-awake")
        case .toggleAgentWatch: L("Toggle Agent watch")
        case .disconnectDisplays: L("Disconnect physical displays")
        }
    }
}

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var keyLabel: String
    static let initial = Shortcut(keyCode: UInt32(kVK_ANSI_K),
                                  modifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "K")

    func matches(_ other: Self) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    var display: String {
        var text = ""
        if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + keyLabel
    }

    static func from(_ event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        let labels: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc",
                                       123: "←", 124: "→", 125: "↓", 126: "↑"]
        let ansi: [UInt16: String] = [0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",
            12:"Q",13:"W",14:"E",15:"R",16:"Y",17:"T",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"=",
            25:"9",26:"7",27:"-",28:"8",29:"0",30:"]",31:"O",32:"U",33:"[",34:"I",35:"P",37:"L",38:"J",
            39:"'",40:"K",41:";",42:"\\",43:",",44:"/",45:"N",46:"M",47:".",50:"`",
            122:"F1",120:"F2",99:"F3",118:"F4",96:"F5",97:"F6",98:"F7",100:"F8",101:"F9",109:"F10",103:"F11",111:"F12"]
        let label = labels[event.keyCode] ?? ansi[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "Key \(event.keyCode)"
        return Shortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers, keyLabel: label)
    }
}

@MainActor
final class HotKey {
    static let preferenceKey = "velaShortcuts"
    private static let legacyPreferenceKey = "shortcut"
    private let defaults: UserDefaults
    private var handler: EventHandlerRef?
    private var registrations: [ShortcutAction: EventHotKeyRef] = [:]
    private(set) var shortcuts: [ShortcutAction: Shortcut]
    var suspended = false
    var onPress: ((ShortcutAction) -> Void)?
    var onRecordedPress: ((Shortcut) -> Void)?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.preferenceKey),
           let saved = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            shortcuts = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.compactMap { action in
                saved[action.rawValue].map { (action, $0) }
            })
        } else {
            let legacy = defaults.data(forKey: Self.legacyPreferenceKey)
                .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
            shortcuts = [.toggleKeepAwake: legacy ?? .initial]
        }
    }

    func start() throws {
        try install()
        var firstError: Error?
        for action in ShortcutAction.allCases {
            guard let shortcut = shortcuts[action] else { continue }
            do { try register(shortcut, for: action) }
            catch { if firstError == nil { firstError = error } }
        }
        if let firstError { throw firstError }
    }

    private func install() throws {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard result == noErr, key.signature == 0x41575054 else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                let owner = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                guard let action = ShortcutAction.allCases.first(where: { $0.eventID == key.id }),
                      owner.registrations[action] != nil, let shortcut = owner.shortcuts[action] else {
                    return OSStatus(eventNotHandledErr)
                }
                if owner.suspended { owner.onRecordedPress?(shortcut) }
                else { owner.onPress?(action) }
                return noErr
            }
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if result != noErr { throw error(result) }
    }

    func setShortcut(_ candidate: Shortcut?, for action: ShortcutAction) throws {
        var updated = shortcuts
        updated[action] = candidate
        let data = try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: updated.map { ($0.key.rawValue, $0.value) }))
        if let candidate {
            guard !shortcuts.contains(where: { $0.key != action && candidate.matches($0.value) }) else {
                throw error(OSStatus(eventHotKeyExistsErr))
            }
            try install()
            try register(candidate, for: action)
        } else {
            unregister(action)
        }
        shortcuts = updated
        defaults.set(data, forKey: Self.preferenceKey)
        defaults.removeObject(forKey: Self.legacyPreferenceKey)
    }

    func reset() throws {
        try install()
        // The default chord can belong to a different action if it was reassigned.
        let movedDefault = shortcuts.first { action, shortcut in
            action != .toggleKeepAwake && registrations[action] != nil && shortcut.matches(.initial)
        }
        if let movedDefault { unregister(movedDefault.key) }
        do { try register(.initial, for: .toggleKeepAwake) }
        catch {
            if let movedDefault { try? register(movedDefault.value, for: movedDefault.key) }
            throw error
        }
        for action in ShortcutAction.allCases where action != .toggleKeepAwake { unregister(action) }
        shortcuts = [.toggleKeepAwake: .initial]
        defaults.removeObject(forKey: Self.preferenceKey)
        defaults.removeObject(forKey: Self.legacyPreferenceKey)
    }

    private func register(_ candidate: Shortcut, for action: ShortcutAction) throws {
        if registrations[action] != nil && shortcuts[action]?.matches(candidate) == true { return }
        var next: EventHotKeyRef?
        let result = RegisterEventHotKey(candidate.keyCode, candidate.modifiers,
            EventHotKeyID(signature: 0x41575054, id: action.eventID), GetApplicationEventTarget(), 0, &next)
        guard result == noErr, let next else { throw error(result) }
        unregister(action)
        registrations[action] = next
    }

    private func unregister(_ action: ShortcutAction) {
        if let registration = registrations.removeValue(forKey: action) { UnregisterEventHotKey(registration) }
    }

    func stop() {
        for registration in registrations.values { UnregisterEventHotKey(registration) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func error(_ code: OSStatus) -> NSError {
        let message = code == eventHotKeyExistsErr
            ? L("This shortcut is already in use. Choose another combination. Your existing shortcut was preserved.")
            : L("Unable to register shortcut ({0}). Choose another combination or use the menu bar.", "\(code)")
        return NSError(domain: "Vela.HotKey", code: Int(code), userInfo: [NSLocalizedDescriptionKey: message])
    }
}
