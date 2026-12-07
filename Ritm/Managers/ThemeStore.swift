import Observation
import SwiftUI
import WidgetKit

/// The current theme. Views read it through `LinearGradient.brand` and `Color.ritmAccent`;
/// because it's observable, every screen re-colors instantly when it changes.
@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    private(set) var theme: AppTheme = .saved

    private init() {}

    func select(_ theme: AppTheme) {
        self.theme = theme
        SharedStore.defaults.set(theme.rawValue, forKey: AppTheme.storageKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Falls back to the default theme if the current one is no longer unlocked.
    func validate(level: Int) {
        if theme.requiredLevel > level { select(.purple) }
    }
}

extension Color {
    static var ritmAccent: Color { ThemeStore.shared.theme.accent }
    static var ritmGradientColors: [Color] { ThemeStore.shared.theme.colors }
}

extension Achievement {
    /// Badge points → level (100 points per level).
    static func level(forPoints points: Int) -> Int { points / 100 + 1 }

    static func points(for unlocked: [Achievement]) -> Int {
        unlocked.reduce(0) { $0 + $1.tier.points }
    }
}
