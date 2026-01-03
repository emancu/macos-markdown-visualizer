import SwiftUI
import Combine

enum AppTheme: String, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    case sand = "Sand"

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
        switch currentTheme {
        case .system:
            return systemColorScheme == .dark ? "dark" : "light"
        case .light:
            return "light"
        case .dark:
            return "dark"
        case .sand:
            return "sand"
        }
    }
}
