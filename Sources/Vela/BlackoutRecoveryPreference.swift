import Foundation
import VelaLocalization

enum BlackoutRecoveryPreference: String, CaseIterable {
    case desktop
    case systemLockScreen
    case privacyScreen

    static let key = "blackoutRecovery"

    static func load(from defaults: UserDefaults) -> Self {
        defaults.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .desktop
    }

    var title: String {
        switch self {
        case .desktop: L("Show desktop")
        case .systemLockScreen: L("Show macOS lock screen")
        case .privacyScreen: L("Show Vela Privacy Screen")
        }
    }
}
