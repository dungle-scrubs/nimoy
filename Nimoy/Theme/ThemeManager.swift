import Foundation
import Observation

/// Manages theme loading and persistence using UserDefaults.
///
/// Uses the macOS 14 `@Observable` macro for finer-grained view dependency
/// tracking: views only re-render when the theme properties they actually read
/// (`currentTheme`/`currentThemeId`) change, rather than on any whole-object
/// publish as with `ObservableObject`.
@MainActor
@Observable
final class ThemeManager {
    static let shared = ThemeManager()

    private static let themeKey = "selectedTheme"

    private(set) var currentTheme: Theme = BuiltInThemes.default
    private(set) var currentThemeId: String = "dark"

    let availableThemes: [String: Theme] = BuiltInThemes.all

    private init() {
        loadTheme()
    }

    // MARK: - Public API

    /// Set theme by ID
    func setTheme(_ themeId: String) {
        guard let theme = availableThemes[themeId] else { return }
        currentThemeId = themeId
        currentTheme = theme
        UserDefaults.standard.set(themeId, forKey: Self.themeKey)
    }

    /// Get list of available theme IDs sorted alphabetically
    var themeIds: [String] {
        Array(availableThemes.keys).sorted()
    }

    // MARK: - Private

    private func loadTheme() {
        let savedThemeId = UserDefaults.standard.string(forKey: Self.themeKey) ?? "dark"

        if let theme = availableThemes[savedThemeId] {
            currentThemeId = savedThemeId
            currentTheme = theme
        } else {
            currentThemeId = "dark"
            currentTheme = BuiltInThemes.default
        }
    }
}
