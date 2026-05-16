import SwiftUI
import AppKit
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

    // Per-window initial theme (consumed once by ContentView on first render).
    // Keyed by ObjectIdentifier of the NSWindow.
    private var pendingWindowThemes: [ObjectIdentifier: AppTheme] = [:]

    // Live per-window theme tracking — kept in sync by ContentView so the
    // SessionManager can persist it on quit.
    private var activeWindowThemes: [ObjectIdentifier: AppTheme] = [:]

    func setActiveTheme(_ theme: AppTheme, for window: NSWindow) {
        activeWindowThemes[ObjectIdentifier(window)] = theme
    }

    func activeTheme(for window: NSWindow) -> AppTheme? {
        return activeWindowThemes[ObjectIdentifier(window)]
    }

    func clearActiveTheme(for window: NSWindow) {
        activeWindowThemes.removeValue(forKey: ObjectIdentifier(window))
    }

    private init() {
        let stored = UserDefaults.standard.string(forKey: "selectedTheme") ?? "system"
        self.currentTheme = AppTheme.allCases.first { $0.storageKey == stored } ?? .system
    }

    func setPendingTheme(_ theme: AppTheme, for window: NSWindow) {
        pendingWindowThemes[ObjectIdentifier(window)] = theme
    }

    func consumePendingTheme(for window: NSWindow) -> AppTheme? {
        return pendingWindowThemes.removeValue(forKey: ObjectIdentifier(window))
    }

    static func theme(forStorageKey key: String) -> AppTheme? {
        return AppTheme.allCases.first { $0.storageKey == key }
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
