import SwiftUI
import Combine

enum AppTheme: String, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    case sand = "Sand"
    case catppuccinFrappe = "Catppuccin Frappé"
    case catppuccinLatte = "Catppuccin Latte"
    case nord = "Nord"
    case snowStorm = "Snow Storm"
    case aurora = "Aurora"
    case auroraLight = "Aurora Light"

    var storageKey: String {
        return rawValue.lowercased()
    }
}

class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var currentTheme: AppTheme {
        didSet {
            UserDefaults.standard.set(currentTheme.storageKey, forKey: "selectedTheme")
        }
    }

    private init() {
        let stored = UserDefaults.standard.string(forKey: "selectedTheme") ?? "system"
        self.currentTheme = AppTheme.allCases.first { $0.storageKey == stored } ?? .system
    }

    func resolveTheme(systemColorScheme: ColorScheme) -> String {
        return resolveTheme(for: currentTheme, systemColorScheme: systemColorScheme)
    }

    func resolveTheme(for theme: AppTheme, systemColorScheme: ColorScheme) -> String {
        switch theme {
        case .system:
            return systemColorScheme == .dark ? "dark" : "light"
        case .light:
            return "light"
        case .dark:
            return "dark"
        case .sand:
            return "sand"
        case .catppuccinFrappe:
            return "catppuccin-frappe"
        case .catppuccinLatte:
            return "catppuccin-latte"
        case .nord:
            return "nord"
        case .snowStorm:
            return "snow-storm"
        case .aurora:
            return "aurora"
        case .auroraLight:
            return "aurora-light"
        }
    }
}
